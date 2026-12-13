import Foundation

/// 日本語整形ルール — ~/workspace/typeless-free/cleanup_rules.md / cleanup.py の
/// Swift への正確な移植。ルールを勝手に変えていない。
/// 処理順序（cleanup_rules.md 通り）:
///   1. 空白の正規化
///   2. フィラー除去
///   3. 言い直し反映
///   4. フィラー除去（もう一度）
///   5. 繰り返し除去
///   6. 辞書置換
///   7. 句読点補完
/// 空文字が入力されたら空文字をそのまま返す。
public enum Cleanup {

    // MARK: - フィラー

    /// 強いフィラー（文頭・「、」の直後なら消す）。長いものから順に。
    public static let strongFillers: [String] = [
        "えっとー", "えーっと", "えーと", "えっと",
        "あのー", "あの", "えー", "うーん", "うーん",
        "あー", "えっとぉ",
    ]

    /// 弱いフィラー（文頭・「、」の直後で、後ろに「、」が続く場合だけ消す）
    public static let softFillers: [String] = ["まあ", "なんか", "ええと"]

    /// 言い直しマーカー（長いものから順に。正規表現の選択順のため順序が重要）
    public static let correctionMarkers: [String] = [
        "じゃなくて", "じゃなく", "ではなくて", "ではなく", "いや", "えっと", "えーと",
    ]

    // MARK: - 入口

    public static func cleanupRule(_ text: String, dictionary: [String: String]? = nil) -> String {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return "" }
        var result = text.trimmingCharacters(in: .whitespaces)
        result = collapseWhitespace(result)
        result = removeFillers(result)
        result = fixSelfCorrection(result)
        result = removeFillers(result) // 言い直しで露出したフィラーも除く
        result = removeRepetitions(result)
        result = applyDictionary(result, dictionary: dictionary)
        result = addPunctuation(result)
        return result.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 1. 空白の正規化

    static func collapseWhitespace(_ text: String) -> String {
        let parts = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        return parts.joined(separator: " ")
    }

    // MARK: - 2. フィラー除去

    /// 文頭または「、」の直後に現れたフィラーだけ消す。
    /// 「あの人」の「あの」のように後ろに別の文字が続く場合は消さない。
    /// 連続フィラーは消えなくなるまで繰り返し適用する。
    public static func removeFillers(_ text: String) -> String {
        var result = text
        var previous: String?
        while previous != result {
            previous = result
            result = removeFillersOnce(result, fillers: strongFillers, requireTrailingComma: false)
            result = removeFillersOnce(result, fillers: softFillers, requireTrailingComma: true)
        }
        // 残った「、、」を「、」にまとめ、文頭の「、」を消す
        result = result.replacingOccurrences(of: "[、,]{2,}", with: "、", options: .regularExpression)
        result = result.replacingOccurrences(of: "^[、,\\s]+", with: "", options: .regularExpression)
        return collapseWhitespace(result)
    }

    /// フィラー1回分の除去。Python の _FILLER_RE / _SOFT_RE と同じ意味。
    /// 強いフィラー: (^|[、,\s])(filler)([、,\s]|$)
    /// 弱いフィラー: (^|[、,\s])(filler)([、,\s])
    /// 置換後は区切り文字（グループ1）だけ残す。
    static func removeFillersOnce(_ text: String, fillers: [String], requireTrailingComma: Bool) -> String {
        let escaped = fillers.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let trailing = requireTrailingComma ? "[、,\\s]" : "[、,\\s]|$"
        let pattern = "(^|[、,\\s])(\(escaped))(\(trailing))"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        // 置換は $1（区切り）だけ残す。末尾に $ がマッチした場合は空になる。
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1")
    }

    // MARK: - 3. 言い直し反映

    /// 「X、いや Y」「X、じゃなくて Y」「X、えっと Y」など。
    /// X のうち「は」または「が」より後ろだけを Y で置き換える。
    /// 「は / が」が無ければ Y だけ残す。最大3回まで繰り返す。
    public static func fixSelfCorrection(_ text: String) -> String {
        var result = text
        for _ in 0..<3 {
            let (next, changed) = applyCorrectionOnce(result)
            result = next
            if !changed { break }
        }
        return result
    }

    static func applyCorrectionOnce(_ text: String) -> (String, Bool) {
        let escapedMarkers = correctionMarkers.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        // 「、」あり型: ^(.+?)[、,]\s*(marker)[、,\s]*(.+)$
        let commaPattern = "^(.+?)[、,]\\s*(\(escapedMarkers))[、,\\s]*(.+)$"
        if let match = firstMatch(pattern: commaPattern, in: text), match.count == 4 {
            return replaceCorrection(before: match[1], after: match[3])
        }
        // 「、」なし直結型: ^(.+?)(いや|じゃなくて|ではなくて)(.+)$
        let directPattern = "^(.+?)(いや|じゃなくて|ではなくて)(.+)$"
        if let match = firstMatch(pattern: directPattern, in: text), match.count == 4 {
            return replaceCorrection(before: match[1], after: match[3])
        }
        return (text, false)
    }

    /// before / after を受け取り、「は / が」の位置で分割して置き換える。
    static func replaceCorrection(before: String, after: String) -> (String, Bool) {
        let b = before.trimmingCharacters(in: .whitespaces)
        let a = after.trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty, !a.isEmpty else { return (before, false) }
        // 「は / が」より前を残す。Python の ^(.+[はが])(.+)$ と同じく
        // 最後の「は / が」までを prefix とする（. + は貪欲）。
        if let prefix = prefixUpToLastHaGa(b) {
            return (prefix + a, true)
        }
        return (a, true)
    }

    /// 文字列の最後の「は」または「が」まで（それを含む）を返す。無ければ nil。
    static func prefixUpToLastHaGa(_ text: String) -> String? {
        var lastIndex: String.Index?
        for idx in text.indices {
            if text[idx] == "は" || text[idx] == "が" {
                lastIndex = idx
            }
        }
        guard let idx = lastIndex else { return nil }
        return String(text[...idx])
    }

    /// 正規表現の最初のマッチをキャプチャ群の配列で返す。[0]=全体、[1...]=群。
    static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        var groups: [String] = []
        for i in 0..<match.numberOfRanges {
            let r = match.range(at: i)
            if r.location == NSNotFound {
                groups.append("")
            } else if let swiftRange = Range(r, in: text) {
                groups.append(String(text[swiftRange]))
            } else {
                groups.append("")
            }
        }
        return groups
    }

    // MARK: - 5. 繰り返し除去

    /// 「今日は、今日は雨です」→「今日は雨です」
    /// 「すごいすごい」→「すごい」
    /// 注意: 「走って、走って」のような意図的な強調も1つになる（仕様上の制限）。
    public static func removeRepetitions(_ text: String) -> String {
        // 「、」区切りの chunk が直後に重複したら1つにする
        var parts: [String] = []
        // 「、」を区切りとして保持しながら分割する
        var current = ""
        for ch in text {
            if ch == "、" {
                parts.append(current)
                parts.append("、")
                current = ""
            } else {
                current.append(ch)
            }
        }
        parts.append(current)

        var out: [String] = []
        for part in parts {
            if part == "、" {
                out.append(part)
                continue
            }
            if out.count >= 2, out[out.count - 2] == part, !part.trimmingCharacters(in: .whitespaces).isEmpty {
                continue // 直前の chunk と同じ
            }
            out.append(part)
        }
        var result = out.joined()
        // 「X、X…」型の重複（chunk の末尾だけが重なっている場合も含む）
        result = result.replacingOccurrences(of: "(.{1,12}?)、\\1(?=[^、]|$)", with: "$1", options: .regularExpression)
        // くっついた繰り返し（2文字以上の塊が2回以上）
        result = result.replacingOccurrences(of: "(.{2,}?)\\1{1,}", with: "$1", options: .regularExpression)
        return result
    }

    // MARK: - 6. 辞書置換

    /// 長いキーから順に単純置換する。「_」で始まるキーは使わない。
    public static func applyDictionary(_ text: String, dictionary: [String: String]?) -> String {
        guard let dictionary = dictionary, !dictionary.isEmpty else { return text }
        var result = text
        let items = dictionary.filter { !$0.key.hasPrefix("_") }
            .sorted { $0.key.count > $1.key.count }
        for (key, value) in items where result.contains(key) {
            result = result.replacingOccurrences(of: key, with: value)
        }
        return result
    }

    // MARK: - 7. 句読点補完

    public static func addPunctuation(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        result = result.replacingOccurrences(of: "。+", with: "。", options: .regularExpression)
        result = result.replacingOccurrences(of: "、+", with: "、", options: .regularExpression)
        // 句読点が全く無く、文が45文字より長い場合、「て / で」の後ろに「、」を1つだけ入れる
        if !result.contains("。") && !result.contains("、") && result.count > 45 {
            let chars = Array(result)
            // Python の text[15:35] に対する [てで](?=[^、]{10,}) と同じ範囲で探す
            let start = min(15, chars.count)
            let end = min(35, chars.count)
            if start < end {
                for i in start..<end {
                    if chars[i] == "て" || chars[i] == "で" {
                        let rest = String(chars[(i + 1)...])
                        if rest.count >= 10 && !rest.contains("、") {
                            result = String(chars[0...i]) + "、" + String(chars[(i + 1)...])
                            break
                        }
                    }
                }
            }
        }
        // 文末に句読点が無ければ「。」を付ける
        if let last = result.last, !"。！？!?".contains(last) {
            result += "。"
        }
        return result
    }

    // MARK: - LLMガード用: 類似度（difflib の代わり）

    /// レーベンシュタイン距離から類似度を計算する（0.0〜1.0）。
    /// cleanup_rules.md の「difflib.SequenceMatcher の代わり」に対応。
    public static func similarity(_ a: String, _ b: String) -> Double {
        let lhs = Array(a), rhs = Array(b)
        if lhs.isEmpty && rhs.isEmpty { return 1.0 }
        if lhs.isEmpty || rhs.isEmpty { return 0.0 }
        let distance = levenshtein(lhs, rhs)
        let maxLen = max(lhs.count, rhs.count)
        return 1.0 - Double(distance) / Double(maxLen)
    }

    public static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }

    /// LLM結果の採用判定（cleanup.py の llm_guard と同じ条件）。
    /// すべて満たす場合のみ LLM結果を採用し、そうでなければルール版を返す。
    /// 条件: 空でない、長さ比 0.5〜2.0、類似度 0.5 以上。
    public static func llmGuard(ruleText: String, llmText: String) -> String {
        let trimmed = llmText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ruleText }
        guard !ruleText.isEmpty else { return trimmed }
        let ratio = Double(trimmed.count) / Double(ruleText.count)
        guard (0.5...2.0).contains(ratio) else { return ruleText }
        guard similarity(ruleText, trimmed) >= 0.5 else { return ruleText }
        return trimmed
    }
}
