import SwiftUI

/// コンテナアプリのメイン画面。
/// タブ: 設定 / 辞書 / 使い方
struct ContentView: View {
    @EnvironmentObject var store: SettingsStore
    @State private var showingKey = false

    var body: some View {
        TabView {
            SettingsTabView(showingKey: $showingKey)
                .tabItem { Label("設定", systemImage: "gear") }
            DictionaryEditorView()
                .tabItem { Label("辞書", systemImage: "book") }
            HowToView()
                .tabItem { Label("使い方", systemImage: "questionmark.circle") }
        }
        .environmentObject(store)
    }
}

struct SettingsTabView: View {
    @EnvironmentObject var store: SettingsStore
    @Binding var showingKey: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("モード") {
                    Picker("音声入力の方法", selection: $store.mode) {
                        Text("Groq優先（キーがある場合）").tag("groq")
                        Text("端末のみ（キー不要）").tag("device")
                    }
                    .pickerStyle(.inline)
                    Text("Groq優先でも、キーが無ければ自動で端末のみになります。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Groq APIキー（任意・無料枠）") {
                    SecureField("gsk_…", text: $store.groqApiKey)
                    Toggle("キーを表示する", isOn: $showingKey)
                    if showingKey {
                        Text(store.groqApiKey.isEmpty ? "（未入力）" : store.groqApiKey)
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                    Text("無料で取得できます。クレジットカードは不要です。詳しくは README の「Groq無料キーの取り方」を見てください。キーはこのiPhoneの中の App Group にだけ保存され、コードには書きません。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("キーを削除する", role: .destructive) {
                        store.groqApiKey = ""
                        GroqKeyStore.deleteKey()
                    }
                    .disabled(store.groqApiKey.isEmpty)
                }

                Section("テスト") {
                    Text("テストはキーボードから行います。Muse など任意のアプリの入力欄で、このキーボードに切り替えてマイクを押して話してください。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("無料音声入力")
        }
    }
}

struct HowToView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("キーボードを追加する") {
                    Text("1. 設定 → 一般 → キーボード → キーボード\n2. 新しいキーボードを追加\n3. 「無料音声入力」を選ぶ\n4. 「フルアクセスを許可」をオンにする")
                }
                Section("使う") {
                    Text("1. Muse など入力欄をタップする\n2. 地球儀ボタンで「無料音声入力」に切り替える\n3. 大きなマイクを押して話す\n4. 話し終わったらもう一度押す\n5. 整った日本語がそのまま入る")
                }
                Section("注意") {
                    Text("・フルアクセスは、キーボードが音声認識のためにネットワーク（Groq使用時）と App Group の辞書・設定を読むために必要です。\n・端末のみモードでも、SFSpeechRecognizer を使う場合は音声認識の許可が必要です。\n・無料Apple IDで入れた場合、7日で期限が切れます。AltServer を起動したまま同じWi-Fiにつないでおくと自動更新されます。")
                        .font(.caption)
                }
            }
            .navigationTitle("使い方")
        }
    }
}
