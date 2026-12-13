import Foundation

/// Groq API クライアント（無料枠）。
/// - 音声認識: POST https://api.groq.com/openai/v1/audio/transcriptions
///   model=whisper-large-v3-turbo, language=ja
/// - LLM整形: POST https://api.groq.com/openai/v1/chat/completions
///   model=llama-3.3-70b-versatile
/// APIキーはコードに直書きしない。コンテナアプリの設定画面でユーザーが入力し、
/// App Group の UserDefaults / Keychain に保存したものを読み出す。
/// キーが無ければ Groq は呼ばない（呼び出し側がフォールバックへ回す）。
public struct GroqClient {

    public static let transcriptionURL = URL(string: "https://api.groq.com/openai/v1/audio/transcriptions")!
    public static let chatURL = URL(string: "https://api.groq.com/openai/v1/chat/completions")!
    public static let sttModel = "whisper-large-v3-turbo"
    public static let llmModel = "llama-3.3-70b-versatile"

    /// LLM整形のシステムプロンプト（cleanup.py の LLM_SYSTEM_PROMPT と同じ要点）。
    public static let llmSystemPrompt = """
あなたは日本語の音声入力の整形器です。入力は音声認識の生テキストです。次の規則だけを守って整形してください。
1. フィラー（えーと、あの、うーん等）を消す。
2. 言い直しは最後の意図だけ残す。
3. 句読点を補い、箇条書きは改行で整える。
4. 意味・固有名詞・数字を絶対に変えない。言い換え・要約・追加はしない。
5. 出力は整形後の文章だけ。説明や前置きは出さない。
"""

    public let apiKey: String

    public init(apiKey: String) {
        self.apiKey = apiKey
    }

    public var hasKey: Bool { !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: - 音声認識（Whisper）

    /// WAVファイルを Groq Whisper に送り、日本語の認識結果を返す。
    public func transcribe(audioFileURL: URL) async throws -> String {
        let audioData = try Data(contentsOf: audioFileURL)
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: Self.transcriptionURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        var body = Data()
        func appendField(name: String, value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        appendField(name: "model", value: Self.sttModel)
        appendField(name: "language", value: "ja")
        appendField(name: "response_format", value: "json")
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"recording.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? ""
            throw GroqError.httpError(message)
        }
        struct TranscriptionResponse: Decodable { let text: String }
        let decoded = try JSONDecoder().decode(TranscriptionResponse.self, from: data)
        return decoded.text
    }

    // MARK: - LLM整形

    /// ルール版で整えた文章を LLM でさらに整える。失敗時は例外を投げる。
    /// 呼び出し側は必ず Cleanup.llmGuard で照合し、変わりすぎたらルール版を使うこと。
    public func cleanupWithLLM(_ ruleText: String) async throws -> String {
        var request = URLRequest(url: Self.chatURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        struct ChatMessage: Encodable { let role: String; let content: String }
        struct ChatRequest: Encodable {
            let model: String
            let messages: [ChatMessage]
            let temperature: Double
        }
        let payload = ChatRequest(
            model: Self.llmModel,
            messages: [
                ChatMessage(role: "system", content: Self.llmSystemPrompt),
                ChatMessage(role: "user", content: ruleText),
            ],
            temperature: 0.0
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? ""
            throw GroqError.httpError(message)
        }
        struct ChatResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content else {
            throw GroqError.emptyResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// ルール版 → LLM整形 → ガード、の一連の流れ。失敗時はルール版を返す。
    public func cleanup(_ ruleText: String) async -> String {
        do {
            let llm = try await cleanupWithLLM(ruleText)
            return Cleanup.llmGuard(ruleText: ruleText, llmText: llm)
        } catch {
            return ruleText
        }
    }

    public enum GroqError: Error, LocalizedError {
        case httpError(String)
        case emptyResponse
        public var errorDescription: String? {
            switch self {
            case .httpError(let message): return "Groq API error: \(message)"
            case .emptyResponse: return "Groq API returned an empty response"
            }
        }
    }
}

/// Groq APIキーの保存・読み出し（App Group UserDefaults）。
/// キーはコードに直書きしない。コンテナアプリの設定画面で入力する。
/// 注: 本格運用では Keychain（App Group 共有）への移行を推奨する。
/// ここではキーボード拡張からも読めるよう App Group UserDefaults を使う。
public enum GroqKeyStore {
    public static let key = "groqApiKey"
    public static let modeKey = "dictationMode" // "groq" / "device"

    public static func loadKey() -> String? {
        SharedDictionary.sharedDefaults?.string(forKey: key)
    }

    public static func saveKey(_ value: String) {
        SharedDictionary.sharedDefaults?.set(value, forKey: key)
    }

    public static func deleteKey() {
        SharedDictionary.sharedDefaults?.removeObject(forKey: key)
    }

    /// モード選択。デフォルトは "groq"（キーがある場合のみ Groq を使い、無ければ端末のみ）。
    public static func loadMode() -> String {
        SharedDictionary.sharedDefaults?.string(forKey: modeKey) ?? "groq"
    }

    public static func saveMode(_ mode: String) {
        SharedDictionary.sharedDefaults?.set(mode, forKey: modeKey)
    }
}
