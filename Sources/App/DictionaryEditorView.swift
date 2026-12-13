import SwiftUI

/// 辞書の追加・削除・一覧。
/// 初期辞書（天晴、白瀬澪など）はここに表示され、消すこともできる。
/// 追加した分は App Group に保存され、キーボード側にもすぐ反映される。
struct DictionaryEditorView: View {
    @EnvironmentObject var store: SettingsStore
    @State private var newReading = ""
    @State private var newCorrect = ""

    var body: some View {
        NavigationStack {
            List {
                Section("追加する") {
                    TextField("よみ（ひらがな）例: てんせい", text: $newReading)
                        .autocapitalization(.none)
                    TextField("正しい表記 例: 天晴", text: $newCorrect)
                    Button("追加する") {
                        let reading = newReading.trimmingCharacters(in: .whitespaces)
                        let correct = newCorrect.trimmingCharacters(in: .whitespaces)
                        guard !reading.isEmpty, !correct.isEmpty else { return }
                        store.addDictionaryEntry(reading: reading, correct: correct)
                        newReading = ""
                        newCorrect = ""
                    }
                    .disabled(newReading.isEmpty || newCorrect.isEmpty)
                }
                Section("登録済み（長いキーから順に適用されます）") {
                    ForEach(store.allDictionaryEntries, id: \.reading) { entry in
                        HStack {
                            Text(entry.reading)
                            Spacer()
                            Text("→")
                                .foregroundStyle(.secondary)
                            Text(entry.correct)
                                .fontWeight(.medium)
                        }
                        .swipeActions {
                            Button("削除", role: .destructive) {
                                store.removeDictionaryEntry(reading: entry.reading)
                            }
                        }
                    }
                }
            }
            .navigationTitle("辞書")
        }
    }
}
