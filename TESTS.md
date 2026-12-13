# テスト・チェック結果

このLinux環境では Xcodeコンパイルができないため、Swiftの構文チェックの代わりに
下記の3つを行った。初回の GitHub Actions ビルドでコンパイル確認が必須。

## 1. cleanup_rules.md との対応表（Cleanup.swift）

| cleanup_rules.md のルール | Cleanup.swift の対応 | 備考 |
| --- | --- | --- |
| 処理順序 1〜7（空白→フィラー→言い直し→フィラー→繰り返し→辞書→句読点） | `Cleanup.cleanupRule` | 順序はそのまま。空文字は空文字を返す |
| 強いフィラー11種（文頭・「、」直後のみ） | `strongFillers` + `removeFillersOnce(requireTrailingComma: false)` | `えっとー, えーっと, えーと, えっと, あのー, あの, えー, うーん, うーん, あー, えっとぉ` |
| 弱いフィラー3種（後ろに「、」が続く場合のみ） | `softFillers` + `removeFillersOnce(requireTrailingComma: true)` | `まあ, なんか, ええと` |
| 「あの人」の「あの」は消さない | 同上の正規表現 `(^|[、,\s])(filler)([、,\s]|$)` | 後ろに別文字が続く場合はマッチしない |
| 連続フィラーは消えなくなるまで繰り返す | `removeFillers` の `while previous != result` ループ | cleanup.py と同じ |
| 残った「、、」→「、」、文頭の「、」を消す | `removeFillers` 末尾の正規表現2行 | cleanup.py と同じ |
| 言い直し「、」あり型（いや / じゃなくて / ではなくて 等） | `applyCorrectionOnce` の commaPattern | マーカーは長い順 `じゃなくて, じゃなく, ではなくて, ではなく, いや, えっと, えーと` |
| 言い直し「、」なし直結型 | `applyCorrectionOnce` の directPattern `(いや|じゃなくて|ではなくて)` | cleanup.py の `_CORRECTION_NOCOMMA_RE` と同じ |
| 「は / が」より前を残し、後ろだけ置き換え | `replaceCorrection` + `prefixUpToLastHaGa` | 最後の「は / が」までを残す（Pythonの貪欲 `.+` と同じ） |
| 「は / が」が無ければYだけ残す | `replaceCorrection` のフォールバック | cleanup.py と同じ |
| 言い直しは最大3回まで | `fixSelfCorrection` の `for _ in 0..<3` | cleanup.py と同じ |
| 繰り返し除去「、」区切り | `removeRepetitions` の chunk 分割・重複除去 | 「今日は、今日は雨です」→「今日は雨です」 |
| 繰り返し除去「X、X」型・くっついた繰り返し | `removeRepetitions` の正規表現2行 | `(.{1,12}?)、\1` と `(.{2,}?)\1{1,}` |
| 意図的な強調も1つになる制限 | 同上（仕様上の制限として README / cleanup_rules.md と同じ） | 「走って、走って」も1つになる |
| 辞書置換（長いキーから順に、「_」始まりは使わない） | `applyDictionary` | ソートはキー長の降順 |
| 初期辞書10件 | `SharedDictionary.defaultDictionary`（Dictionary.swift） | dictionary.json と同じ内容 |
| 句読点補完（「。。」「、、」を1つに） | `addPunctuation` 先頭2行 | cleanup.py と同じ |
| 句読点が無く45文字より長い場合「て / で」の後ろに「、」を1つ | `addPunctuation` の 15〜35文字目を調べる部分 | cleanup.py の `text[15:35]` と同じ範囲 |
| 文末に句読点が無ければ「。」を付ける | `addPunctuation` 末尾 | `。！？!?` のいずれも無ければ付ける |
| LLMガード（長さ比0.5〜2.0、類似度0.5以上、空は却下） | `Cleanup.llmGuard` + `similarity` / `levenshtein` | difflib の代わりにレーベンシュタイン距離から類似度を計算 |
| LLMプロンプトの要点 | `GroqClient.llmSystemPrompt` | cleanup.py の `LLM_SYSTEM_PROMPT` と同じ5規則 |
| LLM失敗時はルール版を返す | `GroqClient.cleanup` の do/catch | cleanup.py の `cleanup()` と同じ |

### 移植元のテスト実績（参考）
- 移植元の `~/workspace/typeless-free/test_cleanup.py` は 20 passed, 0 failed（2026-12-13時点）。
- Swift版の同等テストはこの環境では実行できない。初回ビルド後に Xcode Test への移植を推奨する。

## 2. YAML構文チェック（実測）

実行コマンド:
```bash
python3 -c "import yaml; yaml.safe_load(open(f))"  # project.yml / .github/workflows/ios-build.yml
```

結果（2026-12-13、Linux、Python 3.12）:
- `project.yml` — YAML OK、トップキー: `name, options, settings, targets`
- `.github/workflows/ios-build.yml` — YAML OK、トップキー: `name, on, jobs`、runs-on: `macos-15`

## 3. Swiftファイルの括弧・ブレース対応チェック（実測）

簡易スクリプトで `{` / `}`、`(` / `)`、`[` / `]` の数を数えた。
すべて差分 0（対応が取れている）だった。ただしこれは構文の正しさを保証しない。

| ファイル | 行数 | 括弧差分 |
| --- | --- | --- |
| Sources/App/ContentView.swift | 87 | 0 / 0 / 0 |
| Sources/App/DictionaryEditorView.swift | 49 | 0 / 0 / 0 |
| Sources/App/FreeDictationApp.swift | 17 | 0 / 0 / 0 |
| Sources/App/SettingsStore.swift | 42 | 0 / 0 / 0 |
| Sources/Keyboard/AudioRecorder.swift | 99 | 0 / 0 / 0 |
| Sources/Keyboard/GroqClient.swift | 170 | 0 / 0 / 0 |
| Sources/Keyboard/KeyboardViewController.swift | 228 | 0 / 0 / 0 |
| Sources/Keyboard/SpeechFallback.swift | 109 | 0 / 0 / 0 |
| Sources/Shared/Cleanup.swift | 290 | 0 / 0 / 0 |
| Sources/Shared/Dictionary.swift | 91 | 0 / 0 / 0 |

## 4. GitHub Actions での初回ビルドで確認が必要な点（残課題）

この環境では Xcode が無いため、下記は未確認。初回ビルドで必ず確認すること。

### 2026-12-13 16:11 に直したビルド確実落ち3件（初回ビルド前に修正済み）

1. **SpeechAnalyzer を削除** — `SpeechFallback.swift` は iOS 26 の
   `SpeechAnalyzer` / `SpeechTranscriber` を使っていたが、Xcode 16 /
   iOS 18.3 SDK にはその型が存在しないため、`@available` を付けても
   「型が見つからない」でコンパイルが落ちる。SFSpeechRecognizer 一本に
   絞った。iOS 26 対応を復活させる場合は Xcode 26 / macos-26 へ
   ワークフローごと上げる必要がある。
2. **キーボード拡張の埋め込み** — `project.yml` でアプリからキーボードへの
   依存が `embed: false` になっていた。XcodeGen ではアプリの依存は
   デフォルトで埋め込むが、明示の `false` が勝つため、`.app` に
   `.appex` が入らずキーボードが出てこない。`embed: true` に修正済み。
3. **AppIcon の指定を削除** — `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`
   があったが、リポジトリに Assets.xcassets / AppIcon が無いため、
   アイコンが見つからずビルドが落ちる。設定を削除し、デフォルトアイコンで
   動くようにした。アイコンを付けたい場合は Assets.xcassets を追加してから
   設定を戻すこと。

### 初回ビルドで確認すること

1. **XcodeGen が project.yml を読んで .xcodeproj を作れるか**
   - `project.yml` の `targets.FreeDictationKeyboard.type: app-extension` と
     `NSExtension` の info.properties が XcodeGen で正しく展開されるか。
   - `entitlements.path` と `info.path` の参照が解決されるか。
2. **Xcode のバージョン**
   - workflow は `Xcode_16.app` を優先し、無ければ `Xcode.app` にフォールバックする。
     macos-15 ランナーに入っている Xcode の実際のパス・バージョンを確認すること。
     iOS 18.3 の SDK が無い場合は Xcode / ランナーのバージョンを上げること。
3. **KeyboardViewController の Principal Class**
   - `NSExtensionPrincipalClass: KeyboardViewController` が
     モジュール名付きで解決されるか。解決しない場合は
     `$(PRODUCT_MODULE_NAME).KeyboardViewController` に変えること。
4. **App Groups の有効化**
   - Bundle ID と App Group ID を自分のものに変えた後、Apple ID の
     App Groups capability が有効になっているか確認すること。
     無料Apple IDでも App Groups は使えるが、初回は Xcode / App Store Connect 側の
     設定が必要になる場合がある。
5. **unsigned ビルドの .app 検索**
   - workflow は DerivedData から `FreeDictationApp.app` を探す。
     パスが変わった場合は `xcodebuild` の `-derivedDataPath` を固定すること。
6. **キーボードの実機テスト**
   - インストール後、Muse のチャット欄で地球儀ボタンから切り替え、
     マイク → 認識 → 整形 → 挿入までの一連の流れを実機で確認すること。
   - Groqキーあり / なし、端末のみモードの3通りを試すこと。
