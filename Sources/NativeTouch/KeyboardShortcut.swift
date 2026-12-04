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

    struct Stroke: Equatable {
        let keyCode: CGKeyCode
        let isDown: Bool
        /// A modifier key changes the flags. It has no key down or key up event.
        let isModifier: Bool
        let flags: CGEventFlags
    }

    // The order of the modifier keys as a person presses them, with the bit that tells the left key of the pair.
    private static let modifierKeys: [(mask: CGEventFlags, keyCode: CGKeyCode, leftKey: UInt64)] = [
        (.maskControl, 59, 0x1), (.maskAlternate, 58, 0x20), (.maskShift, 56, 0x2), (.maskCommand, 55, 0x8),
    ]
    private static let nonCoalesced = CGEventFlags(rawValue: 0x100)
    private static let arrowKeys: ClosedRange<CGKeyCode> = 123...126

    /// The same events as a keyboard sends. macOS ignored an arrow key event that had only the Control flag,
    /// and it ignored the same event with the Control key down as a key down event.
    var strokes: [Stroke] {
        let modifiers = Self.modifierKeys.filter { flags.contains($0.mask) }
        var others = flags.subtracting(CGEventFlags(Self.modifierKeys.map(\.mask)))
        // A keyboard sets the function flag on each arrow key, but System Settings does not store it in the shortcut.
        if Self.arrowKeys.contains(keyCode) { others.insert(.maskSecondaryFn) }
        var held = Self.nonCoalesced
        var strokes: [Stroke] = []
        for modifier in modifiers {
            held.formUnion([modifier.mask, CGEventFlags(rawValue: modifier.leftKey)])
            strokes.append(Stroke(keyCode: modifier.keyCode, isDown: true, isModifier: true, flags: held))
        }
        strokes.append(Stroke(keyCode: keyCode, isDown: true, isModifier: false, flags: held.union(others)))
        strokes.append(Stroke(keyCode: keyCode, isDown: false, isModifier: false, flags: held.union(others)))
        for modifier in modifiers.reversed() {
            held.subtract([modifier.mask, CGEventFlags(rawValue: modifier.leftKey)])
            strokes.append(Stroke(keyCode: modifier.keyCode, isDown: false, isModifier: true, flags: held))
        }
        return strokes
    }

    static let source = CGEventSource(stateID: .hidSystemState)

    /// The first event that the app posted after launch took 1 to 3 seconds, and the next ones took less than 1 ms.
    /// A null event does nothing, so posting one at launch moves that wait out of the first swipe.
    static func prepare() {
        CGEvent(source: source)?.post(tap: .cghidEventTap)
    }

    /// Needs the Accessibility permission, which the app already has for the Dock taps.
    func post() {
        let source = Self.source
        for stroke in strokes {
            let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: stroke.isDown)
            if stroke.isModifier { event?.type = .flagsChanged }
            event?.flags = stroke.flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
