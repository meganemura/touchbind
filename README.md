<img src="docs/icon.png" alt="" width="128">

# TouchBind

TouchBind connects a USB touch panel to [Touch on Mac](https://developer.apple.com/touch-on-mac/), the native touch of macOS 27.
Apps get real fingers, so taps, scroll with momentum and pinch work.
The Dock and Mission Control ignore the touches of the tested panel, so TouchBind presses the Dock item or the window under a tap.

## Tested panels

| Panel | macOS |
| --- | --- |
| Acer PM161QT A1 | 27.2.1 |

Other panels are untested.
To report another panel, open About TouchBind from the TouchBind menu, and click Copy under the diagnostic info.
Then open an issue with the ["Another panel" template](https://github.com/meganemura/touchbind/issues/new?template=other-panel.yml) and paste the text.

## Requirements

- macOS 27 or later for native touch. Tested on macOS 27.2.1.
- Xcode 27 to build.
- Two permissions: Input Monitoring and Accessibility.

TouchBind needs no root access, no special entitlement and no driver.

## Install

1. Download `TouchBind-<version>.dmg` from [GitHub Releases](https://github.com/meganemura/touchbind/releases).
2. Open the disk image and drag TouchBind to Applications.
3. Open TouchBind. The app has no Developer ID signature, so macOS blocks the first open.
4. Open System Settings > Privacy & Security. Click "Open Anyway" for TouchBind, and confirm.
5. When macOS asks, allow TouchBind in Input Monitoring and in Accessibility.

TouchBind lives in the menu bar. A filled hand shows that native touch is on.
If the menu bar hides the icon, open the app again. It shows the menu, or the permission that is missing.
To open TouchBind when you log in, click Launch at Login in its menu.

After an update, macOS can ask for the two permissions again, because the ad hoc signature changes with each build.

## Gestures

TouchBind follows the trackpad settings in System Settings > Trackpad > More Gestures.
A three- or four-finger swipe on the panel moves between Spaces and full-screen apps, or opens Mission Control or App Exposé, as on the trackpad.
The Space, Mission Control, or App Exposé moves with your hand, and you can take a swipe back before you lift.
A quick flick changes the Space after a short move.
These gesture events have no public API in macOS. If they do not work well, click Swipe Follows Fingers in the TouchBind menu to turn it off.
When it is off, TouchBind presses the keyboard shortcuts of the actions when you lift.
For the shortcuts, keep the Mission Control shortcuts on in System Settings > Keyboard > Keyboard Shortcuts.
While a swipe follows your hand, the app under it gets no touches, as on the trackpad.
An app such as Chrome can then miss the lift of your hand and ignore later touches until it restarts.
If this happens, click Hold Touches During Swipes in the TouchBind menu to turn it off. Then the app under a swipe gets its touches and can scroll.
Swipe between pages and the swipe from the edge for Notification Center are not supported.
To turn the gestures off, click Trackpad Gestures in the TouchBind menu.

## Build and open

```sh
scripts/build-app.sh
open build/TouchBind.app
```

The script signs the app ad hoc, so macOS can ask for the two permissions again after each build.
To keep the permissions across your builds, set `SIGN_IDENTITY` to a signing identity in your keychain,
for example an Apple Development identity.
`scripts/build-app.sh dmg` also makes the disk image `build/TouchBind-<version>.dmg`.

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
