# Native touch: how macOS accepts the panel

Investigated on 2026-12-04 with macOS 27.2.1 (26B131), Apple silicon, SIP on.

## How macOS accepts a digitizer

macOS must know which display a digitizer belongs to.
WindowServer reads a `displayUUID` string from the HID event service when the digitizer attaches.
Without it, the log says "digitizer service has no usable displayUUID property" and WindowServer ignores every touch.
WindowServer does not read the property again after the attach.
A [disassembly of the same build](https://github.com/chenye168/housi-native-touch/blob/main/analysis/acceptance-check.md)
reports the rule in detail.

## The route that the app uses

1. A user process calls `IORegistryEntrySetCFProperty` on the `AppleUserHIDEventService` of the digitizer, key `displayUUID`.
   The call does not change the registry entry. The value goes into the `HIDEventServiceProperties` of the service,
   where WindowServer reads it. Root is not necessary.
2. The value must be there before the attach. The app writes it in a `kIOFirstMatchNotification` callback.
   In a test, the write came 3 ms before WindowServer attached the digitizer with the value.
3. Each new binding calls `IOUSBHostDevice.reset()`, so that macOS attaches the panel again.
   A service can carry the value although macOS attached it without the value, and nothing tells these apart.
   The reset needs no root and took 63 ms.
4. After a replug the value is gone, so step 2 runs for each new service.
   When the digitizer service is missing, the reset makes macOS create it again.
5. The write and the notification run on a queue of their own, and the reset runs on another queue.
   When the write waited for the main thread, WindowServer attached the panel first.
6. The app reads feature report 6 only after the binding. Then the panel sends multi-touch reports.
   A panel in multi-touch mode without a display confuses the pointer of macOS.

## Routes that were tried or rejected

| Route | Result |
|---|---|
| Virtual touchscreen (CoreHID `HIDVirtualDevice`) with `displayUUID` | Worked, Dock taps included. Needs `com.apple.developer.hid.virtual.device`, which Apple grants without review only for development signing |
| `IOHIDUserDevice` as root | IOHIDFamily checks only the entitlement, so root does not help |
| `IOHIDServiceClientSetProperty` from a user process | Returned false |
| Private flag `SupportExternalTouchscreen` | The disassembly reports no fallback |

## Why the Dock ignores the panel

The Dock accepts a contact only if its digitizer type is finger.
The HID event driver marks a contact as finger only when the descriptor has TouchValid (0x0D/0x47) with value 1.
This panel has no TouchValid, so each contact is a hand, and the Dock drops it. Apps do not make this check.
No property or feature report changes the type. A virtual device or a custom driver could add TouchValid, but both need entitlements.
The app therefore reads the reports and presses the Dock item under a tap through Accessibility.

## Open questions

- Does native touch survive sleep and a restart of the Mac?
- Will a macOS update break `displayUUID`? It is undocumented.
