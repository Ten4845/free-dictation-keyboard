import Foundation

/// 辞書の読み込み・保存。
/// 保存先は App Group の UserDefaults（suiteName: group.com.example.freedictation）。
/// コンテナアプリとキーボード拡張の両方から同じ辞書を読める。
/// Bundle ID と App Group ID は、自分のものに変えたらここも同じ値に変えること。
public enum SharedDictionary {

    public static let appGroupID = "group.com.example.freedictation"
    public static let userDefaultsKey = "customDictionary"
    public static let builtInDictionaryKey = "builtInDictionary"

    /// 初期辞書。~/workspace/typeless-free/dictionary.json と同じ内容。
    /// 「_」で始まるキーはコメント用で、辞書としては使わない。
    public static let defaultDictionary: [String: String] = [
        "あい": "AI",
        "あまはれ": "天晴",
        "きゃりあしふと": "キャリアシフト",
        "きゃりあしふとあいてぃー": "キャリアシフトIT",
        "しらせ みお": "白瀬澪",
        "しらせみお": "白瀬澪",
        "てん57798": "ten57798",
        "てんせい": "天晴",
        "てんはれ": "天晴",
        "白瀬みお": "白瀬澪",
    ]

    public static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    /// 有効な辞書を返す。ユーザーが追加・削除した分と初期辞書を合体させる。
    /// ユーザー追加分が初期辞書と同じキーを指定した場合はユーザー追加分が勝つ。
    public static func load() -> [String: String] {
        var result = defaultDictionary
        if let defaults = sharedDefaults,
           let data = defaults.data(forKey: userDefaultsKey),
           let custom = try? JSONDecoder().decode([String: String].self, from: data) {
            for (key, value) in custom where !key.hasPrefix("_") {
                result[key] = value
            }
        }
        // 削除されたキーを反映する
        if let defaults = sharedDefaults,
           let removed = defaults.array(forKey: "removedDictionaryKeys") as? [String] {
            for key in removed {
                result.removeValue(forKey: key)
            }
        }
        return result.filter { !$0.key.hasPrefix("_") }
    }

    /// ユーザー追加分の辞書だけを返す（初期辞書は含まない）。
    public static func loadCustom() -> [String: String] {
        guard let defaults = sharedDefaults,
              let data = defaults.data(forKey: userDefaultsKey),
              let custom = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return custom.filter { !$0.key.hasPrefix("_") }
    }

    /// ユーザー追加分の辞書をまるごと保存する。
    public static func saveCustom(_ dictionary: [String: String]) {
        guard let defaults = sharedDefaults,
              let data = try? JSONEncoder().encode(dictionary) else { return }
        defaults.set(data, forKey: userDefaultsKey)
    }

    public static func addEntry(reading: String, correct: String) {
        var custom = loadCustom()
        custom[reading] = correct
        saveCustom(custom)
        // 削除リストに入っていたら外す
        var removed = (sharedDefaults?.array(forKey: "removedDictionaryKeys") as? [String]) ?? []
        removed.removeAll { $0 == reading }
        sharedDefaults?.set(removed, forKey: "removedDictionaryKeys")
    }

    public static func removeEntry(reading: String) {
        var custom = loadCustom()
        custom.removeValue(forKey: reading)
        saveCustom(custom)
        // 初期辞書のキーを消した場合は削除リストに記録する
        if defaultDictionary[reading] != nil {
            var removed = (sharedDefaults?.array(forKey: "removedDictionaryKeys") as? [String]) ?? []
            if !removed.contains(reading) { removed.append(reading) }
            sharedDefaults?.set(removed, forKey: "removedDictionaryKeys")
        }
    }
}
