import Foundation
import Speech

/// Groqキー無し時のフォールバック音声認識。
/// 追加課金なし・Apple標準の SFSpeechRecognizer（ja-JP）だけを使う。
///
/// 以前は iOS 26 の SpeechAnalyzer を優先する作りにしていたが、
/// SpeechAnalyzer は iOS 26 SDK（Xcode 26）でしかコンパイルできず、
/// このプロジェクトの Xcode 16 / iOS 18.3 では「型が見つからない」で
/// 初回ビルドが確実に落ちるため、2026-12-13 に削除した。
/// 端末のみモードは SFSpeechRecognizer 一本にする。
/// 認識精度を上げたい場合は Groq Whisper（無料枠）を使うこと。
/// （このファイル自体は生の認識結果だけを返し、整形は呼び出し側が行う）
public enum SpeechFallback {

    /// 録音ファイル（WAV）を認識して生テキストを返す。
    public static func transcribeAudioFile(url: URL) async throws -> String {
        return try await transcribeWithSpeechRecognizer(url: url)
    }

    // MARK: - SFSpeechRecognizer（ja-JP、Apple標準・追加課金なし）

    static func transcribeWithSpeechRecognizer(url: URL) async throws -> String {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP")) else {
            throw SpeechFallbackError.recognizerUnavailable
        }
        guard recognizer.isAvailable else {
            throw SpeechFallbackError.recognizerUnavailable
        }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard status == .authorized else {
            throw SpeechFallbackError.notAuthorized
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        // オンデバイス認識が使える場合はそれを優先する（オフラインでも動く）
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        return try await withCheckedThrowingContinuation { continuation in
            var finished = false
            let task = recognizer.recognitionTask(with: request) { result, error in
                if finished { return }
                if let error = error {
                    finished = true
                    continuation.resume(throwing: error)
                    return
                }
                if let result = result, result.isFinal {
                    finished = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                }
            }
            // タスクが生きている間はキャンセルしない。タイムアウトは呼び出し側で扱う。
            _ = task
        }
    }

    public enum SpeechFallbackError: Error, LocalizedError {
        case recognizerUnavailable
        case notAuthorized
        public var errorDescription: String? {
            switch self {
            case .recognizerUnavailable: return "音声認識が利用できません"
            case .notAuthorized: return "音声認識の許可が必要です。設定から許可してください"
            }
        }
    }
}
