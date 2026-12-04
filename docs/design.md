# Design

| Part | Job |
|---|---|
| `Panel` | The USB identity and the display name of the panel, feature report 6, the layout of report 4, and the mapping to the display |
| `Lifecycle` | What the app knows (permissions, panel, display, binding) and the work that a change asks for |
| `Binding` | Write the display into the digitizer before macOS attaches it, and reset the USB device |
| `Digitizer` | Listen to the digitizer after the binding, switch the panel to multi-touch, and keep the result of that switch and the report counts since launch |
| `TapDetector` | Find taps in the finger frames |
| `SwipeDetector` | Find three- and four-finger swipes in the finger frames |
| `LiveSwipe` | Follow a swipe between Spaces while the hand moves, and decide at the lift whether the Space changes |
| `DockSwipe` | Build and post the dock swipe gesture events that a trackpad gives |
| `GestureSettings` | Read the trackpad settings and the gesture settings of the Dock, and give the action for a swipe |
| `KeyboardShortcut` | Read the keyboard shortcut of an action from the symbolic hotkeys, and post it |
| `SystemItem` | Press the Dock item or the Mission Control window under a tap |
| `Diagnostics` | Collect the HID interfaces of each USB device with a digitizer, the state of `Digitizer`, the gesture settings and the screens, and write them as text for an issue about another panel |
| `AboutWindow` | Show the version and the diagnostic info, and copy the text that the person sees |
| `main.swift` | Run the effects of `Lifecycle`, give the finger frames to both detectors, and show the state in the menu bar |

All parts are in `Sources/NativeTouch`.

## Decisions

- **Native touch only.** An earlier version also posted pointer events when native touch was not available.
  It had to seize the panel and track drags and scrolls. macOS 27 accepts the panel as a touchscreen,
  so the app does not have that path.
- **One value for the lifecycle.** `Lifecycle` has no IOKit or AppKit calls. Its tests pin the order of the work:
  bind before the panel listens, keep the binding over a disconnect, and unbind when the display goes away.
- **Listen, and seize while a swipe follows the hand.** macOS reads the touches, and the app reads the same reports
  to find taps and swipes. macOS 27 gives the touches of the panel to the app under them on a path that no event tap sees,
  so a page scrolls under a three-finger swipe. The trackpad keeps the touches of a swipe from apps.
  With Hold Touches During Swipes on, `Digitizer` seizes the panel while a swipe follows the hand, and macOS gets no touches.
  The panel goes back at the first report with no finger. The panel sends only one such report, so macOS and the app
  under the hand do not see the hand lift. Chrome then kept a touch and ignored one-finger scrolls until it restarted.
  The item is on by default, because the trackpad also keeps the touches of a swipe from apps. It can be turned off
  for apps that get stuck.
  The page can also move a little before the swipe begins.
- **The listener matches the touch screen by any usage pair.** The primary usage keys show only the first top-level collection
  of an interface, so `Digitizer` uses `IOHIDDeviceConformsTo`, which checks every usage pair.
- **Same taps as the previous app.** A test feeds random frames to `TapDetector` and to the gesture recognizer
  of the previous app. Both must find the same taps.
- **Find the display once per screen change.** The lookup walks every screen on the main thread,
  and the panel can send a report for each frame of a touch.
- **Follow the trackpad settings.** macOS does not run the trackpad gestures for the panel.
  TouchBind has no gesture settings of its own, only a menu item that turns the gestures off.
  The person sets the gestures once for the trackpad, and the panel does the same.
  A missing key has the value that macOS uses for it. The app reads the settings for each swipe,
  so a change in System Settings applies to the next swipe. A swipe is rare, so the reads cost little.
- **Post the shortcut of the person.** macOS has no public API that moves to another Space or opens App Exposé.
  The Dock does these actions for keyboard shortcuts, so the app posts the shortcut that the person set,
  or the shortcut that macOS gives an entry without a value. When the person turned the shortcut off,
  the app posts nothing and logs one line. Swipe between pages has no shortcut that all apps share, so it is out of scope.
- **One swipe for each touch sequence, decided at the lift.** The tested panel loses the fingers of a moving hand again and
  again, and gives a finger that comes back a new ID. Three fingers are often down together only for a moment,
  and sometimes all fingers are up for a moment in the middle of a swipe.
  So `SwipeDetector` takes the most fingers that were down together as the count of the swipe, and adds up the mean step
  of the fingers that stay down from one frame to the next, while two or more are down. The sequence ends when no finger
  lands for 0.2 seconds after the last lift. The panel sends no report while no finger is down, so a timer ends it. Then
  a move of more than 80 points on one axis gives a swipe. A diagonal move, a shorter move, or a fifth finger gives none,
  because a wrong Space change is worse than a missed one. A hand that moves back before it lifts gives none, as on the trackpad.
  The move starts again when more fingers land, because a hand lands one finger at a time.
  A swipe gives no Dock tap, because `TapDetector` ignores a sequence with a second finger.
- **The pointer goes to the panel before a swipe acts.** macOS moves the Spaces of the display under the pointer,
  and a touch does not move the pointer. So when the pointer is on another display, the app moves it to the middle
  of the panel first. It warps the pointer, because a posted move can reach the Dock after the swipe. The pointer stays
  there after the swipe.
- **A swipe between Spaces follows the hand.** The Dock moves a Space with the hand only for the gesture events
  of a trackpad, and macOS has no public API for them. So `DockSwipe` builds them: a dock control CGEvent that carries
  an IOHID fluid touch gesture, as macOS 27 reads it. The layout comes from open source projects that do the same,
  and a test reads the event back through macOS. The panel is much wider than a trackpad, so a move of half its width
  is one Space. A lift after a quarter of a Space changes it, and so does a quick flick at the lift. A swipe up or down
  opens Mission Control or App Exposé with the hand in the same way.
  Because the format is private, Swipe Follows Fingers in the menu turns it off, and then
  the app posts the keyboard shortcut as before. It is also off when this macOS lacks one of the private functions.
- **Log to os_log.** The app writes no log file. The log has state changes and gesture actions only, and never finger positions.
- **Ad hoc signature by default.** The script picked the first Apple Development identity before,
  so the signature of a release depended on the keychain of the person who built it. Now it signs ad hoc on every machine.
  A downloaded copy has no Developer ID signature, so macOS blocks the first open until the person clicks Open Anyway.
  The cost is that macOS can ask for the two permissions again after an update, because the ad hoc signature changes with each build.
  `SIGN_IDENTITY` names a stable identity, which keeps the permissions across builds.
- **A new version on main makes the release.** When main gets a version in `scripts/build-app.sh` that has no release,
  the release workflow builds the dmg on a GitHub runner, makes the tag such as `v0.1.0`, and publishes the release,
  so a release does not depend on the machine of a person. The version lives only in the script,
  so the tag and the version in the app cannot differ. The release job runs in the `release` environment,
  which only main can use and which waits for the approval of the maintainer, so a push alone does not publish.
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
