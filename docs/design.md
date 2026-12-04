# Design

| Part | Job |
|---|---|
| `Panel` | The USB identity and the display name of the panel, feature report 6, the layout of report 4, and the mapping to the display |
| `Lifecycle` | What the app knows (permissions, panel, display, binding) and the work that a change asks for |
| `Binding` | Write the display into the digitizer before macOS attaches it, and reset the USB device |
| `Digitizer` | Listen to the digitizer after the binding, switch the panel to multi-touch, and keep the result of that switch and the report counts since launch |
| `TapDetector` | Find taps in the finger frames |
| `DockItem` | Press the Dock item under a tap |
| `Diagnostics` | Collect the HID interfaces of each USB device with a digitizer, the state of `Digitizer` and the screens, and write them as text for an issue about another panel |
| `AboutWindow` | Show the version and the diagnostic info, and copy the text that the person sees |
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
- **Ad hoc signature by default.** The script picked the first Apple Development identity before,
  so the signature of a release depended on the keychain of the person who built it. Now it signs ad hoc on every machine.
  A downloaded copy has no Developer ID signature, so macOS blocks the first open until the person clicks Open Anyway.
  The cost is that macOS can ask for the two permissions again after an update, because the ad hoc signature changes with each build.
  `SIGN_IDENTITY` names a stable identity, which keeps the permissions across builds.
- **Diagnostics read the registry, not the device.** The HID properties are in the IORegistry, so the text is complete before
  the person grants Input Monitoring. The collection never opens a device and never reads a touch.
  It also adds two values that `Digitizer` holds, the result of the read of feature report 6 and the number of input reports
  for each report ID since launch. The counts tell whether the panel switched to multi-touch. They hold no finger positions.
- **Every interface of the USB device.** The collection groups the HID interfaces by vendor ID, product ID and location ID,
  and keeps each group that has a digitizer interface. The interfaces of one USB device share its location ID,
  and a second unit on another port has another one, so no walk up the registry is necessary.
  A panel can send mouse reports from another interface before the switch, and the text shows that interface too.
- **No serial numbers and no display UUIDs.** A serial number identifies one unit and tells nothing about how a panel works.
  A display UUID stays the same for one monitor for years. The collection compares the displayUUID of each event service
  with the UUIDs of the screens and keeps only the result, such as "matches Screen 2".
  No value that the text reads holds a display UUID, so the text cannot show one.
  The text is a pure function of plain values, so a test pins it without a panel.
- **One place for the name.** `scripts/build-app.sh` sets the product name, the bundle identifier and the version.
  The app reads its name and its version from the bundle. The Swift module has a name that is not the product name, so a rename does not touch it.
