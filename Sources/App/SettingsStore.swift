import Foundation

/// コンテナアプリの設定の保持。
/// Groq APIキーとモード、辞書は App Group の UserDefaults に保存し、
/// キーボード拡張からも同じ値を読めるようにする。
/// APIキーはコードに直書きしない。ユーザーが設定画面で入力するだけ。
final class SettingsStore: ObservableObject {

    @Published var groqApiKey: String = "" {
        didSet { GroqKeyStore.saveKey(groqApiKey) }
    }

    /// "groq"（キーがある場合のみ Groq を使う）/ "device"（端末のみ）
    @Published var mode: String = "groq" {
        didSet { GroqKeyStore.saveMode(mode) }
    }

    @Published var dictionary: [String: String] = [:]

    init() {
        groqApiKey = GroqKeyStore.loadKey() ?? ""
        mode = GroqKeyStore.loadMode()
        dictionary = SharedDictionary.loadCustom()
    }

    func addDictionaryEntry(reading: String, correct: String) {
        SharedDictionary.addEntry(reading: reading, correct: correct)
        dictionary = SharedDictionary.loadCustom()
    }

    func removeDictionaryEntry(reading: String) {
        SharedDictionary.removeEntry(reading: reading)
        dictionary = SharedDictionary.loadCustom()
    }

    /// 辞書の一覧（初期辞書 + ユーザー追加分）。表示用。
    var allDictionaryEntries: [(reading: String, correct: String)] {
        SharedDictionary.load()
            .sorted { $0.key < $1.key }
            .map { (reading: $0.key, correct: $0.value) }
    }
}
