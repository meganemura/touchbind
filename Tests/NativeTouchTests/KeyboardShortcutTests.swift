import CoreGraphics
import Testing
@testable import NativeTouch

private let controlArrow = CGEventFlags(rawValue: 0x240000)

/// The entries of com.apple.symbolichotkeys as macOS writes them.
private let hotKeys: [String: Any] = [
    "32": ["enabled": true, "value": ["parameters": [65535, 126, 0x240000], "type": "standard"]],
    "33": ["enabled": false, "value": ["parameters": [65535, 125, 0x240000], "type": "standard"]],
    "79": ["enabled": true],
    "81": ["enabled": true, "value": ["parameters": [65535, 17, 0x100000], "type": "standard"]],
]

@Test func usesTheShortcutOfThePerson() {
    #expect(KeyboardShortcut.of(.missionControl, in: hotKeys) == KeyboardShortcut(keyCode: 126, flags: controlArrow))
    #expect(KeyboardShortcut.of(.spaceRight, in: hotKeys) == KeyboardShortcut(keyCode: 17, flags: .maskCommand))
}

@Test func entryWithoutAValueHasTheShortcutOfMacOS() {
    #expect(KeyboardShortcut.of(.spaceLeft, in: hotKeys) == KeyboardShortcut(keyCode: 123, flags: controlArrow))
}

@Test func shortcutThatIsOffGivesNone() {
    #expect(KeyboardShortcut.of(.appExpose, in: hotKeys) == nil)
}

@Test func missingEntriesHaveTheShortcutsOfMacOS() {
    #expect(KeyboardShortcut.of(.spaceLeft, in: [:]) == KeyboardShortcut(keyCode: 123, flags: controlArrow))
    #expect(KeyboardShortcut.of(.spaceRight, in: [:]) == KeyboardShortcut(keyCode: 124, flags: controlArrow))
    #expect(KeyboardShortcut.of(.missionControl, in: [:]) == KeyboardShortcut(keyCode: 126, flags: controlArrow))
    #expect(KeyboardShortcut.of(.appExpose, in: [:]) == KeyboardShortcut(keyCode: 125, flags: controlArrow))
}
