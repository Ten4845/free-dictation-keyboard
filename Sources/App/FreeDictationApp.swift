import SwiftUI

/// コンテナアプリの入口。
/// このアプリ自体は入力には使わない。設定（Groqキー、モード、辞書）と
/// キーボードの追加手順の案内、テスト録音だけを行う。
/// 実際の音声入力はキーボード拡張（FreeDictationKeyboard）が行う。
@main
struct FreeDictationApp: App {
    @StateObject private var store = SettingsStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
