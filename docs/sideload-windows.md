# WindowsからiPhoneに入れる手順（AltStore / Sideloadly）

Macが無くても、Windows PCと無料Apple IDだけで入れる。
App Store配布はしない（有料の開発者登録 $99/年が要るため）。

## 前提

- Windows 10 / 11 のPC
- iPhone（iOS 18.3以上）
- 無料のApple ID（専用のサブアカウントでもよい。署名用のIDとして使うだけ）
- USBケーブル（初回）＋同じWi-Fi（更新用）
- 先に GitHub Actions で作った unsigned `.ipa` があること
  （READMEの「Windowsからの入れ方」1〜3を参照）

## 注意（先に読むこと）

- **7日で期限切れ**: 無料Apple IDで署名したアプリは7日で切れる。
  期限が切れるとアプリが開けなくなる。週1回の更新が必要。
- **3つまで**: 無料Apple IDで同時に入れられるサイドロードアプリは3つまで。
- **専用Apple IDでもよい**: 署名に使うApple IDは、ふだん使うApple IDと別でもよい。
  大事なデータのあるIDを署名用に使いたくない場合は、専用のアカウントを作ること。
- **2ファクタ認証を使っている場合**: AltStore / Sideloadly に入れる際、
  アプリ専用パスワードが必要になることがある。
  Apple ID の管理画面で「アプリ専用パスワード」を作って使うこと。

## 共通の準備（AltStore / Sideloadly どちらも）

1. iTunes（Microsoft Store版）をインストールする
2. iCloud for Windows（Microsoft Store版）をインストールする
   - AltServer は Apple のドライバ（Bonjour / USBMUXD）を使うため、この2つが必要
3. iPhoneをUSBでPCにつなぎ、iPhone側で「信頼」をタップする

## AltStore編（週1の更新が楽。おすすめ）

AltStoreは、7日の期限が来る前にWi-Fi経由で自動更新できる仕組み。
AltServer をPCで起動したままにしておくのがコツ。

1. https://altstore.io/ から AltServer for Windows をダウンロードしてインストールする
2. PCのタスクトレイ（右下）の AltServer アイコンをクリックする
3. Install AltStore → 自分のiPhone を選ぶ
4. Apple ID（署名用）とパスワードを入れる（2ファクタ認証の場合はアプリ専用パスワード）
5. iPhoneに AltStore アプリが現れる
6. iPhoneで AltStore を開く → My Apps → 左上の「+」
7. ダウンロードした `.ipa` を選ぶ
   - `.ipa` は Files / iCloud Drive 経由でiPhoneに置いておく
8. AltStore が無料Apple IDで署名してインストールする
9. インストール後、iPhoneで「無料音声入力」アプリを開き、設定を確認する
10. 設定 → 一般 → キーボード → キーボード → 新しいキーボードを追加
    → 「無料音声入力」を選ぶ → 「フルアクセスを許可」をオンにする

### 7日の更新（AltStore）

- AltServer をWindowsで起動したままにしておく
- iPhoneとPCを同じWi-Fiにつないでおく
- 期限が近づくと AltStore が自動で更新する
- 手動で更新したい場合は、AltStore → My Apps → アプリの「Refresh」を押す

## Sideloadly編（1回だけ入れたい場合に手軽）

Sideloadlyは、その場で1回入れるのが一番手軽。ただし自動更新はないので、
7日ごとに同じ手順で入れ直す必要がある。

1. https://sideloadly.io/ から Sideloadly for Windows をダウンロードしてインストールする
2. iPhoneをUSBでPCにつなぐ
3. Sideloadly を開く
4. 左上のデバイス欄に自分のiPhoneが出ていることを確認する
5. `.ipa` をドラッグ＆ドロップする（または「IPA」ボタンから選ぶ）
6. Apple ID（署名用）を入力する
7. Start を押す
8. パスワード（2ファクタ認証の場合はアプリ専用パスワード）を入れる
9. インストールが終わるまで待つ
10. iPhoneで「無料音声入力」アプリを開く
11. 設定 → 一般 → キーボード → キーボード → 新しいキーボードを追加
    → 「無料音声入力」を選ぶ → 「フルアクセスを許可」をオンにする

### 7日の更新（Sideloadly）

- 自動更新はない。7日ごとに上の手順で入れ直す
- 入れ直しても設定・辞書は App Group に残っているため、消えることはない
  （アプリを削除した場合は消えるので、入れ直しの際は上書きインストールにすること）

## うまくいかないとき

- 「信頼されていないデベロッパ」と出る場合:
  設定 → 一般 → VPNとデバイス管理 → 開発者App → 自分のApple ID → 「信頼」を押す
- AltServer がiPhoneを見つけない場合:
  iTunes と iCloud for Windows が入っているか、USBケーブルを差し直すか、
  iPhone側で「信頼」を押し直す
- 「3つまで」の上限に当たった場合:
  使っていないサイドロードアプリを削除するか、別のApple IDで署名する
- キーボードが出てこない場合:
  設定 → 一般 → キーボード → キーボード に「無料音声入力」があるか確認し、
  フルアクセスがオンになっているか確認する
