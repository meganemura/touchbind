<img src="docs/icon.png" alt="" width="128">

# TouchBind

TouchBind は、USB のタッチパネルを macOS 27 のネイティブなタッチ機能 [Touch on Mac](https://developer.apple.com/touch-on-mac/) につなぎます。
アプリは本物の指として受け取るので、タップ、慣性つきのスクロール、ピンチが使えます。
Dock と Mission Control は動作確認済みのパネルのタッチを無視するので、そこでのタップは TouchBind が代わりに Dock の項目やウインドウを押します。

## 動作確認済みのパネル

| パネル | macOS |
| --- | --- |
| Acer PM161QT A1 | 27.2.1 |

ほかのパネルは試していません。
ほかのパネルを報告するときは、TouchBind のメニューから About TouchBind を開き、診断情報の下の Copy を押してください。
そのあと [「Another panel」のテンプレート](https://github.com/meganemura/touchbind/issues/new?template=other-panel.yml)で issue を開き、コピーした文字列を貼ってください。

## 必要なもの

- ネイティブタッチには macOS 27 以降。macOS 27.2.1 で試しました。
- ビルドには Xcode 27。
- 2 つの許可: 入力監視とアクセシビリティ。

root 権限、特別な entitlement、ドライバは要りません。

## インストール

1. [GitHub Releases](https://github.com/meganemura/touchbind/releases) から `TouchBind-<version>.dmg` をダウンロードします。
2. ディスクイメージを開き、TouchBind をアプリケーションフォルダにドラッグします。
3. TouchBind を開きます。Developer ID の署名が無いので、最初は macOS が開くのを止めます。
4. システム設定の「プライバシーとセキュリティ」を開き、TouchBind の「このまま開く」をクリックして、確認に答えます。
5. macOS に聞かれたら、入力監視とアクセシビリティで TouchBind を許可します。

TouchBind はメニューバーに常駐します。塗りつぶした手のアイコンは、ネイティブタッチが有効という意味です。
メニューバーがアイコンを隠したときは、アプリをもう一度開いてください。メニューか、足りない許可の設定画面が開きます。
ログイン時に TouchBind を開くには、メニューの Launch at Login を選んでください。

ad hoc 署名はビルドごとに変わるので、更新のあとで macOS が 2 つの許可をもう一度求めることがあります。

## ジェスチャ

TouchBind は、システム設定の「トラックパッド」>「その他のジェスチャ」の設定に従います。
パネル上で 3 本か 4 本の指でスワイプすると、トラックパッドと同じように、操作スペースやフルスクリーンのアプリを切り替えたり、Mission Control や App Exposé を開いたりします。
操作スペースや Mission Control、App Exposé は手の動きについてきます。指を離す前に戻せば取り消せます。
軽くはじくと、短い動きでも操作スペースが切り替わります。
このジェスチャのイベントには macOS の公開 API がありません。うまく動かないときは、TouchBind のメニューの Swipe Follows Fingers を選んでオフにしてください。
オフのときは、TouchBind は指を離したときに、これらの操作のキーボードショートカットを押します。
キーボードショートカットのために、システム設定の「キーボード」>「キーボードショートカット」で、Mission Control のショートカットをオンのままにしてください。
スワイプが手についてきている間は、トラックパッドと同じく、下にあるアプリにタッチが届きません。
そのため、Chrome などのアプリが指を離したことを受け取れず、再起動するまで後のタッチに反応しなくなることがあります。
そうなったときは、TouchBind のメニューの Hold Touches During Swipes を選んでオフにしてください。オフにすると、スワイプ中のタッチが下にあるアプリにも届き、スクロールすることがあります。
ページ間のスワイプと、通知センターを開く端からのスワイプには対応していません。
ジェスチャを止めるには、TouchBind のメニューの Trackpad Gestures を選んでください。

## ビルドと起動

```sh
scripts/build-app.sh
open build/TouchBind.app
```

script は ad hoc で署名するので、ビルドし直すと macOS が 2 つの許可をもう一度求めることがあります。
自分のビルドで許可を残すには、`SIGN_IDENTITY` にキーチェーンの署名 ID(たとえば Apple Development の ID)を設定してください。
`scripts/build-app.sh dmg` は、ディスクイメージ `build/TouchBind-<version>.dmg` も作ります。

ログの読み方:

```sh
log show --last 10m --predicate 'subsystem == "io.github.meganemura.touchbind"'
```

## 制限

- ディスプレイを回転させないでください。
- Dock の中ではドラッグできません。TouchBind はタップの下の Dock 項目を押すだけです。
- ネイティブタッチは macOS の非公開のプロパティを使います。macOS の更新で動かなくなることがあります。
- ネイティブタッチが始まるとき、パネルが一瞬切断されます。
- ほかのパネルには、`Sources/NativeTouch/Panel.swift` にそのパネルの値が要ります。

## しくみ

macOS がパネルを受け入れるしくみは [docs/native-touch.md](docs/native-touch.md)、アプリの部品と設計判断は [docs/design.md](docs/design.md) にあります(英語)。

## ライセンス

MIT です。[LICENSE](LICENSE) を見てください。
