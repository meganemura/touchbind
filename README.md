# TouchBind

TouchBind makes the touch panel of the Acer PM161QT A1 a native touchscreen on a Mac.
Apps get real fingers, so taps, scroll with momentum and pinch work.
The Dock ignores the touches of this panel, so TouchBind opens the Dock item under a tap.

## Requirements

- macOS 27 or later for native touch. Tested on macOS 27.2.1.
- Xcode 27 to build.
- Two permissions: Input Monitoring and Accessibility.

TouchBind needs no root access, no special entitlement and no driver.

## Build and open

```sh
scripts/build-app.sh
open build/TouchBind.app
```

When macOS asks, allow TouchBind in Input Monitoring and in Accessibility.
TouchBind lives in the menu bar. A filled hand shows that native touch is on.
If the menu bar hides the icon, open the app again. It shows the menu, or the permission that is missing.

The script signs the app with the first Apple Development identity in your keychain.
If there is none, it uses an ad hoc signature.
Set `SIGN_IDENTITY` to choose an identity. A stable identity keeps the permissions across builds.

To read the log:

```sh
log show --last 10m --predicate 'subsystem == "io.github.meganemura.touchbind"'
```

## Limits

- The display must not be rotated.
- You cannot drag in the Dock. TouchBind only presses the Dock item under a tap.
- Native touch uses an undocumented macOS property. A macOS update can break it.
- When native touch starts, the panel disconnects for a moment.
- Other panels need their own values in `Sources/NativeTouch/Panel.swift`.

## How it works

[docs/native-touch.md](docs/native-touch.md) tells how macOS accepts the panel.
[docs/design.md](docs/design.md) tells the parts of the app and the decisions.

## License

MIT. See [LICENSE](LICENSE).

日本語: [README.ja.md](README.ja.md)
