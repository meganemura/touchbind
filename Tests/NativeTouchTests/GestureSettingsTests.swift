import Testing
@testable import NativeTouch

/// The values on a Mac with the default trackpad settings and the App Exposé swipe turned on.
private let defaults: [String: Int] = [
    "TrackpadThreeFingerHorizSwipeGesture": 2, "TrackpadThreeFingerVertSwipeGesture": 2,
    "TrackpadFourFingerHorizSwipeGesture": 2, "TrackpadFourFingerVertSwipeGesture": 2,
]

private func settings(_ trackpad: [String: Int] = defaults, dock: [String: Bool] = ["showAppExposeGestureEnabled": true]) -> GestureSettings {
    GestureSettings(trackpad: { trackpad[$0] }, dock: { dock[$0] })
}

private func action(_ settings: GestureSettings, _ fingers: Swipe.FingerCount, _ direction: Swipe.Direction) -> GestureAction? {
    settings.action(for: Swipe(fingers: fingers, direction: direction))
}

@Test(arguments: [Swipe.FingerCount.three, .four])
func swipesFollowTheTrackpad(fingers: Swipe.FingerCount) {
    #expect(action(settings(), fingers, .left) == .spaceRight)
    #expect(action(settings(), fingers, .right) == .spaceLeft)
    #expect(action(settings(), fingers, .up) == .missionControl)
    #expect(action(settings(), fingers, .down) == .appExpose)
}

@Test func swipeBetweenPagesDoesNothing() {
    let pages = settings(defaults.merging(["TrackpadThreeFingerHorizSwipeGesture": 1]) { $1 })
    #expect(action(pages, .three, .left) == nil)
    #expect(action(pages, .three, .right) == nil)
    #expect(action(pages, .four, .left) == .spaceRight)
}

@Test func swipeThatIsOffDoesNothing() {
    let off = settings(defaults.merging(["TrackpadFourFingerHorizSwipeGesture": 0, "TrackpadFourFingerVertSwipeGesture": 0]) { $1 })
    #expect([Swipe.Direction.left, .right, .up, .down].allSatisfy { action(off, .four, $0) == nil })
    #expect(action(off, .three, .up) == .missionControl)
}

/// macOS turns the three-finger swipes off for three-finger drag, and the four-finger swipes take their place.
@Test func threeFingerDragLeavesTheFourFingerSwipes() {
    let drag = settings(defaults.merging(["TrackpadThreeFingerHorizSwipeGesture": 0, "TrackpadThreeFingerVertSwipeGesture": 0]) { $1 })
    #expect([Swipe.Direction.left, .right, .up, .down].allSatisfy { action(drag, .three, $0) == nil })
    #expect(action(drag, .four, .left) == .spaceRight)
    #expect(action(drag, .four, .up) == .missionControl)
}

@Test func dockSettingsTurnOffMissionControlAndAppExpose() {
    let off = settings(dock: ["showMissionControlGestureEnabled": false, "showAppExposeGestureEnabled": false])
    #expect(action(off, .three, .up) == nil)
    #expect(action(off, .three, .down) == nil)
    #expect(action(off, .three, .left) == .spaceRight)
}

@Test func missingKeysHaveTheValuesOfMacOS() {
    let empty = settings([:], dock: [:])
    #expect(action(empty, .three, .left) == .spaceRight)
    #expect(action(empty, .four, .right) == .spaceLeft)
    #expect(action(empty, .three, .up) == .missionControl)
    #expect(action(empty, .three, .down) == nil)
}

@Test func unknownValueTurnsTheSwipeOff() {
    let unknown = settings(defaults.merging(["TrackpadThreeFingerHorizSwipeGesture": 7, "TrackpadThreeFingerVertSwipeGesture": 1]) { $1 })
    #expect(action(unknown, .three, .left) == nil)
    #expect(action(unknown, .three, .up) == nil)
}

@Test func spaceSwipeFingerCountsFollowTheHorizontalSettings() {
    let settings = GestureSettings(trackpad: { $0 == "TrackpadThreeFingerHorizSwipeGesture" ? 1 : nil }, dock: { _ in nil })
    #expect(settings.spaceSwipeFingerCounts == [4])
}
