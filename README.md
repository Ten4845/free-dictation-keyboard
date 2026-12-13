# 無料音声入力キーボード（iPhone用・Typeless代替）

キーボードを切り替えてマイクを押して話すと、Typeless級に整った日本語が
そのまま入力欄に入る、iPhone用のカスタムキーボード。Museのチャット欄など、
どのアプリの入力欄でも使える。**完全無料（$0）**。

iPhone標準の音声入力は精度が低く誤字が多い、という不満がきっかけ。
標準は文字起こしだけだが、これは音声認識のあとに
フィラー除去・言い直し反映・辞書置換・句読点補完までやってから入れる。

## 何ができるか

- どのアプリでも使えるキーボード拡張（地球儀ボタンで切り替え）
- 大きなマイクボタン → 話す → もう一度押す → 整った文章が入る
- フィラー除去: 「えーと」「あの」「うーん」などを消す（「あの人」の「あの」は消さない）
- 言い直し反映: 「明日は火曜日、いや水曜日です」→「明日は水曜日です。」
- 辞書: 「てんせい」→「天晴」、「しらせみお」→「白瀬澪」など。アプリで追加・削除できる
- 録音の上限は9分（Typelessと同じ）
- エラー時は生の認識結果を入れる（何も入らないよりはマシにする）

## 無料である根拠

| もの | 料金 |
| --- | --- |
| このキーボードのコード | 無料（自作） |
| GitHub Actions の macOS ビルド | 公開リポジトリなら無料 |
| AltStore / Sideloadly でのインストール | 無料 |
| Groq Whisper + Groq LLM | 無料枠（クレジットカード不要）。**使わなくても動く** |
| 端末のみモード（SFSpeechRecognizer） | Apple標準・追加課金なし |

App Store配布はしない。有料の Apple Developer Program（$99/年）が要るため。
代わりに AltStore / Sideloadly で無料Apple IDで入れる。

## 全体の仕組み

```
マイク → 録音 (16kHz モノラル WAV, 上限9分)
  → 音声認識
      ├─ Groqキーあり: Groq Whisper large-v3-turbo（無料枠）
      └─ キーなし / 端末のみモード: SFSpeechRecognizer (ja-JP)
  → 整形 (Cleanup.swift)
      ├─ ルール版（本体。フィラー・言い直し・繰り返し・辞書・句読点）
      └─ Groqキーあり: LLM整形 + ガード（変わりすぎたらルール版を採用）
  → textDocumentProxy.insertText でカーソル位置に挿入
```

APIキーはコードに直書きしない。コンテナアプリの設定画面でユーザーが入力し、
App Group の UserDefaults に保存する。キーが無ければ Groq は呼ばない。

## ファイル構成

```
project.yml                     XcodeGen用（.pbxprojは直接編集しない）
Sources/Shared/Cleanup.swift    整形ロジック（cleanup_rules.mdを移植）
Sources/Shared/Dictionary.swift 辞書の読み書き（App Group）
Sources/Keyboard/KeyboardViewController.swift  キーボードUI・録音→認識→整形→挿入
Sources/Keyboard/AudioRecorder.swift           16kHz WAV録音（上限9分）
Sources/Keyboard/GroqClient.swift              Groq Whisper + LLM整形 + キー保存
Sources/Keyboard/SpeechFallback.swift          SFSpeechRecognizer
Sources/App/                    コンテナアプリ（設定・辞書編集・使い方）
.github/workflows/ios-build.yml  GitHub Actionsで unsigned .ipa を作る
docs/sideload-windows.md         Windowsからの入れ方（AltStore / Sideloadly）
TESTS.md                         チェック結果
```

## Windowsからの入れ方（概要）

詳しくは [docs/sideload-windows.md](docs/sideload-windows.md) を見ること。

1. このリポジトリを GitHub に公開リポジトリとして置く
2. GitHub → Actions → `ios-build` → Run workflow を押す
3. 実行が終わったら Artifacts の `unsigned-ipa` をダウンロードし、解凍して `.ipa` を取り出す
4. Windowsで AltStore または Sideloadly を入れ、無料Apple IDで署名して iPhone に入れる
5. iPhoneで「無料音声入力」アプリを開き、必要なら Groqキーを入れる
6. 設定 → 一般 → キーボード → キーボード → 新しいキーボードを追加 → 「無料音声入力」→ フルアクセスを許可
7. Muse など入力欄で地球儀ボタンから切り替え、マイクを押して話す

## Bundle ID を変える（必ずやること）

仮の値は `com.example.freedictation` / `com.example.freedictation.keyboard`、
App Group は `group.com.example.freedictation`。
自分のもの（例: `com.ten57798.freedictation`）に変える場所は4か所で、
**すべて同じ値にすること**。違うと設定・辞書が共有されない。

1. `project.yml` の `bundleIdPrefix` と各ターゲットの `bundleId`
2. `Sources/Shared/Dictionary.swift` の `appGroupID`
3. `Sources/Keyboard/GroqClient.swift` の `GroqKeyStore` が使う App Group（`SharedDictionary.appGroupID` 経由なので、2を変えれば連動する）
4. `FreeDictationApp.entitlements` / `FreeDictationKeyboard.entitlements` の `group.com.example.freedictation`

## Groq無料キーの取り方（任意）

キーが無くても端末のみモードで動く。精度を上げたい場合だけ。

1. https://console.groq.com/ にアクセスし、無料アカウントを作る（クレジットカード不要）
2. API Keys → Create API Key → キー（`gsk_…`）をコピーする
3. iPhoneの「無料音声入力」アプリ → 設定 → Groq APIキーに貼り付ける
4. モードを「Groq優先」にする

キーを入れない場合は、モードは「端末のみ」にするか、「Groq優先」のままでも
自動で端末のみにフォールバックする。

## 制限事項

- **7日で期限切れ・週1更新が必要**: 無料Apple IDで入れたアプリは7日で署名が切れる。
  AltServer を起動したまま同じWi-Fiにつないでおくと自動更新される。
  詳しくは docs/sideload-windows.md。
- **無料Apple IDは3つまで**: 同時にサイドロードできるアプリは3つまで。
  専用のApple ID（サブアカウント）で署名してもよい。
- **フルアクセスが必要**: キーボードが App Group の辞書・設定を読み、Groq使用時に
  ネットワークを使うために必要。理由はキーボード画面と使い方タブにも書いてある。
- **ネット必須なのはGroq使用時のみ**: 端末のみモードで SFSpeechRecognizer が
  オンデバイス認識を使える場合はオフラインでも動く。
  Groq Whisper / LLM を使う場合はネットが必要。
- **対象は iOS 18.3以上**。
- **このLinux環境では Xcodeコンパイルができない**: 初回は GitHub Actions での
  ビルドで確認が必要。TESTS.md に確認ポイントを書いてある。

## 使い方

1. 入力欄をタップする
2. 地球儀ボタンで「無料音声入力」に切り替える
3. 大きなマイクを押して話す
4. 話し終わったらもう一度押す
5. 整った日本語がそのまま入る。間違っていたら普通にキーボードで直せる
