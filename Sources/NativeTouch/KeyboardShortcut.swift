// Runs a gesture action with the keyboard shortcut that the person set for it in System Settings.
// macOS has no public API that moves to another Space or opens App Exposé, so all four actions take this one path.
// It reads com.apple.symbolichotkeys and never writes it.
import CoreGraphics
import Foundation

struct KeyboardShortcut: Equatable {
    let keyCode: CGKeyCode
    let flags: CGEventFlags

    // Control and the numeric pad flag, which macOS sets for each arrow key.
    private static let controlArrow = CGEventFlags(rawValue: 0x240000)

    /// The shortcut for the action, or nil when the person turned it off.
    /// An entry without a value has the shortcut that macOS gives it.
    static func of(_ action: GestureAction, in hotKeys: [String: Any]) -> KeyboardShortcut? {
        let (id, standard): (String, KeyboardShortcut) = switch action {
        case .spaceLeft: ("79", KeyboardShortcut(keyCode: 123, flags: controlArrow))
        case .spaceRight: ("81", KeyboardShortcut(keyCode: 124, flags: controlArrow))
        case .missionControl: ("32", KeyboardShortcut(keyCode: 126, flags: controlArrow))
        case .appExpose: ("33", KeyboardShortcut(keyCode: 125, flags: controlArrow))
        }
        guard let entry = hotKeys[id] as? [String: Any] else { return standard }
        guard entry["enabled"] as? Bool != false else { return nil }
        // The parameters are the character, the key code and the modifier flags.
        guard let parameters = (entry["value"] as? [String: Any])?["parameters"] as? [Int], parameters.count == 3 else { return standard }
        return KeyboardShortcut(keyCode: CGKeyCode(truncatingIfNeeded: parameters[1]), flags: CGEventFlags(rawValue: UInt64(truncatingIfNeeded: parameters[2])))
    }

    /// Read for each swipe, so a change in System Settings applies to the next swipe.
    static func current(for action: GestureAction) -> KeyboardShortcut? {
        let hotKeys = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
        return of(action, in: hotKeys as? [String: Any] ?? [:])
    }

    /// Needs the Accessibility permission, which the app already has for the Dock taps.
    func post() {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
