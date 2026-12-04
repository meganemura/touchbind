# Design

| Part | Job |
|---|---|
| `Panel` | The USB identity and the display name of the panel, feature report 6, the layout of report 4, and the mapping to the display |
| `Lifecycle` | What the app knows (permissions, panel, display, binding) and the work that a change asks for |
| `Binding` | Write the display into the digitizer before macOS attaches it, and reset the USB device |
| `Digitizer` | Listen to the digitizer after the binding and switch the panel to multi-touch |
| `TapDetector` | Find taps in the finger frames |
| `DockItem` | Press the Dock item under a tap |
| `main.swift` | Run the effects of `Lifecycle` and show the state in the menu bar |

All parts are in `Sources/NativeTouch`.

## Decisions

- **Native touch only.** An earlier version also posted pointer events when native touch was not available.
  It had to seize the panel and track drags and scrolls. macOS 27 accepts the panel as a touchscreen,
  so the app does not have that path.
- **One value for the lifecycle.** `Lifecycle` has no IOKit or AppKit calls. Its tests pin the order of the work:
  bind before the panel listens, keep the binding over a disconnect, and unbind when the display goes away.
- **Listen, never seize.** macOS reads the touches. The app reads the same reports only to find taps for the Dock.
- **The listener matches the touch screen by any usage pair.** The primary usage keys show only the first top-level collection
  of an interface, so `Digitizer` uses `IOHIDDeviceConformsTo`, which checks every usage pair.
- **Same taps as the previous app.** A test feeds random frames to `TapDetector` and to the gesture recognizer
  of the previous app. Both must find the same taps.
- **Find the display once per screen change.** The lookup walks every screen on the main thread,
  and the panel can send a report for each frame of a touch.
- **Log to os_log.** The app writes no log file. The log has state changes only and never finger positions.
- **One place for the name.** `scripts/build-app.sh` sets the product name, the bundle identifier and the version.
  The app reads its name from the bundle. The Swift module has a name that is not the product name, so a rename does not touch it.
