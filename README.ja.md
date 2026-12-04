# TouchBind

TouchBind は、Acer PM161QT A1 のタッチパネルを Mac のネイティブなタッチスクリーンにします。
アプリは本物の指として受け取るので、タップ、慣性つきのスクロール、ピンチが使えます。
Dock はこのパネルのタッチを無視するので、Dock 上のタップは TouchBind が代わりに押します。

## 必要なもの

- ネイティブタッチには macOS 27 以降。macOS 27.2.1 で試しました。
- ビルドには Xcode 27。
- 2 つの許可: 入力監視とアクセシビリティ。

root 権限、特別な entitlement、ドライバは要りません。

## ビルドと起動

```sh
scripts/build-app.sh
open build/TouchBind.app
```

macOS に聞かれたら、入力監視とアクセシビリティで TouchBind を許可してください。
TouchBind はメニューバーに常駐します。塗りつぶした手のアイコンは、ネイティブタッチが有効という意味です。
メニューバーがアイコンを隠したときは、アプリをもう一度開いてください。メニューか、足りない許可の設定画面が開きます。

script は、キーチェーンにある最初の Apple Development の ID で署名します。無ければ ad hoc 署名です。
`SIGN_IDENTITY` で ID を選べます。同じ ID で署名すれば、ビルドし直しても許可が残ります。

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
