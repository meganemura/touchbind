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

/// The flags that a keyboard gives for Control-Right Arrow: the left Control bit, the numeric pad and function flags on the arrow,
/// and the non-coalesced bit on each event.
@Test func controlArrowGivesTheEventsOfAKeyboard() {
    typealias Stroke = KeyboardShortcut.Stroke
    #expect(KeyboardShortcut(keyCode: 124, flags: controlArrow).strokes == [
        Stroke(keyCode: 59, isDown: true, isModifier: true, flags: CGEventFlags(rawValue: 0x40101)),
        Stroke(keyCode: 124, isDown: true, isModifier: false, flags: CGEventFlags(rawValue: 0xa40101)),
        Stroke(keyCode: 124, isDown: false, isModifier: false, flags: CGEventFlags(rawValue: 0xa40101)),
        Stroke(keyCode: 59, isDown: false, isModifier: true, flags: CGEventFlags(rawValue: 0x100)),
    ])
}

@Test func modifierKeysComeUpInTheReverseOrder() {
    typealias Stroke = KeyboardShortcut.Stroke
    let control = CGEventFlags(rawValue: 0x40101)
    let both = CGEventFlags(rawValue: 0x140109)
    #expect(KeyboardShortcut(keyCode: 17, flags: [.maskControl, .maskCommand]).strokes == [
        Stroke(keyCode: 59, isDown: true, isModifier: true, flags: control),
        Stroke(keyCode: 55, isDown: true, isModifier: true, flags: both),
        Stroke(keyCode: 17, isDown: true, isModifier: false, flags: both),
        Stroke(keyCode: 17, isDown: false, isModifier: false, flags: both),
        Stroke(keyCode: 55, isDown: false, isModifier: true, flags: control),
        Stroke(keyCode: 59, isDown: false, isModifier: true, flags: CGEventFlags(rawValue: 0x100)),
    ])
}
