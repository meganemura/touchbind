import CoreGraphics
import Foundation
import Testing
@testable import NativeTouch

private let size = CGSize(width: 1000, height: 500)
private let all = LiveSwipe.FingerCounts(horizontal: [3, 4], up: [3, 4], down: [3, 4])

private func hand(_ count: Int, at x: Double, _ y: Double = 250) -> [Finger] {
    (0..<count).map { Finger(id: $0, point: CGPoint(x: x + Double($0) * 30, y: y)) }
}

/// Moves a hand in steps 10 ms apart and returns every output.
private func move(_ swipe: inout LiveSwipe, _ count: Int, through points: [(Double, Double)], from start: Double = 0, step: Double = 0.01,
                  fingerCounts: LiveSwipe.FingerCounts = all) -> [LiveSwipe.Output] {
    points.enumerated().flatMap { index, point in
        swipe.update(hand(count, at: point.0, point.1), at: start + Double(index) * step, size: size, fingerCounts: fingerCounts)
    }
}

private func lift(_ swipe: inout LiveSwipe) -> [LiveSwipe.Output] {
    _ = swipe.update([], at: 1, size: size, fingerCounts: all)
    return swipe.end(at: 2, size: size)
}

@Test func leftMoveBeginsTowardTheRightSpaceAndFollowsTheHand() {
    var swipe = LiveSwipe()
    #expect(move(&swipe, 3, through: [(500, 250), (490, 250), (470, 250), (400, 250)]) == [
        .began(.horizontal, direction: 1), .changed(.horizontal, 0.06), .changed(.horizontal, 0.2),
    ])
}

@Test func liftAfterAQuarterSpaceCommits() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (450, 250), (300, 250), (200, 250)])
    #expect(lift(&swipe) == [.committed(.horizontal, direction: 1)])
}

@Test func shortMoveCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (530, 250), (560, 250), (590, 250)], step: 0.2)
    #expect(lift(&swipe) == [.cancelled(.horizontal, direction: -1)])
}

@Test func handThatMovesBackCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (300, 250), (480, 250)])
    #expect(lift(&swipe) == [.cancelled(.horizontal, direction: 1)])
}

@Test func handThatGoesPastTheStartTheOtherWayCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (450, 250), (900, 250)])
    #expect(lift(&swipe) == [.cancelled(.horizontal, direction: 1)])
}

@Test func upMoveOpensMissionControlWithTheHand() {
    var swipe = LiveSwipe()
    #expect(move(&swipe, 3, through: [(500, 250), (500, 225), (500, 200)]) == [
        .began(.vertical, direction: 1), .changed(.vertical, 0.25), .changed(.vertical, 0.5),
    ])
    #expect(lift(&swipe) == [.committed(.vertical, direction: 1)])
}

@Test func downMoveIsAppExpose() {
    var swipe = LiveSwipe()
    #expect(move(&swipe, 4, through: [(500, 250), (500, 290)]).first == .began(.vertical, direction: -1))
}

@Test func fingerCountThatTheSettingsDoNotUseGivesNothing() {
    var swipe = LiveSwipe()
    let fourOnly = LiveSwipe.FingerCounts(horizontal: [4], up: [4], down: [4])
    #expect(move(&swipe, 3, through: [(500, 250), (300, 250), (300, 100)], fingerCounts: fourOnly).isEmpty)
    #expect(swipe.live == nil)
}

@Test func appExposeOffGivesNoDownSwipe() {
    var swipe = LiveSwipe()
    let noDown = LiveSwipe.FingerCounts(horizontal: [3], up: [3], down: [])
    #expect(move(&swipe, 3, through: [(500, 250), (500, 350)], fingerCounts: noDown).isEmpty)
}

@Test func shortLiftKeepsTheSwipe() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (450, 250)])
    _ = swipe.update([], at: 0.1, size: size, fingerCounts: all)
    #expect(swipe.end(at: 0.15, size: size).isEmpty)
    #expect(move(&swipe, 3, through: [(450, 250), (350, 250)], from: 0.2) == [.changed(.horizontal, 0.3)])
    #expect(swipe.live?.axis == .horizontal)
}

@Test func fingerAfterTheGapEndsTheSwipeFirst() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (200, 250)])
    _ = swipe.update([], at: 0.1, size: size, fingerCounts: all)
    #expect(swipe.update(hand(3, at: 500), at: 0.5, size: size, fingerCounts: all) == [.committed(.horizontal, direction: 1)])
}

@Test func naturalScrollingTurnsOnlyTheHorizontalSign() {
    #expect(DockSwipe.event(for: .changed(.horizontal, 0.5), naturalScrolling: true).progress == -0.5)
    #expect(DockSwipe.event(for: .changed(.horizontal, 0.5), naturalScrolling: false).progress == 0.5)
    #expect(DockSwipe.event(for: .changed(.vertical, 0.5), naturalScrolling: true).progress == 0.5)
    #expect(DockSwipe.event(for: .committed(.vertical, direction: 1), naturalScrolling: true).velocity > 0)
    #expect(DockSwipe.event(for: .cancelled(.horizontal, direction: 1), naturalScrolling: false).progress < 0)
}

@Test func gestureBytesHaveTheLayoutOfMacOS27() {
    let bytes = DockSwipe.bytes(for: DockSwipe.Event(motion: .horizontal, phase: .changed, progress: 0.5, velocity: 0), timestamp: 7)
    #expect(bytes.count == 68)
    #expect(bytes[0] == 7 && bytes[24] == 1)
    #expect(Array(bytes[28..<36]) == [40, 0, 0, 0, 23, 0, 0, 0])
    #expect(bytes[39] == 2)
    #expect(Array(bytes[60..<64]) == [1, 0, 3, 0])
    #expect(Array(bytes[64..<68]) == [0, 0x80, 0, 0])
}

@Test func endedGestureHasAVelocity() {
    let bytes = DockSwipe.bytes(for: DockSwipe.Event(motion: .horizontal, phase: .ended, progress: 0, velocity: -2), timestamp: 0)
    #expect(bytes.count == 96)
    #expect(bytes[24] == 2 && bytes[39] == 4)
    #expect(Array(bytes[68..<84]) == [28, 0, 0, 0, 9, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0])
    #expect(Array(bytes[84..<88]) == [0, 0, 0xfe, 0xff])
}

@Test func smallestValueKeepsItsSign() {
    #expect(DockSwipe.fixed(1e-9) == 1)
    #expect(DockSwipe.fixed(-1e-9) == UInt32(bitPattern: -1))
    #expect(DockSwipe.fixed(0) == 0)
}

/// macOS reads the bytes back as a dock swipe, so the layout matches what it expects. Nothing is posted.
@Test func cgEventCarriesADockSwipeThatMacOSCanRead() throws {
    typealias CopyIOHIDEvent = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
    typealias GetType = @convention(c) (CFTypeRef) -> UInt32
    typealias GetFloat = @convention(c) (CFTypeRef, UInt32) -> Double
    let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
    let copy = unsafeBitCast(try #require(dlsym(sky, "CGEventCopyIOHIDEvent")), to: CopyIOHIDEvent.self)
    let getType = unsafeBitCast(try #require(dlsym(iokit, "IOHIDEventGetType")), to: GetType.self)
    let getFloat = unsafeBitCast(try #require(dlsym(iokit, "IOHIDEventGetFloatValue")), to: GetFloat.self)
    let event = try #require(DockSwipe.cgEvent(for: DockSwipe.Event(motion: .horizontal, phase: .changed, progress: 0.5, velocity: 0)))
    let hid = try #require(copy(event)?.takeRetainedValue())
    #expect(getType(hid) == 23)
    // A field of a fluid touch gesture is its type shifted left by 16, plus 1 for the motion, 2 for the progress, 5 for the flavor.
    #expect(getFloat(hid, 23 << 16 | 1) == 1)
    #expect(getFloat(hid, 23 << 16 | 2) == 0.5)
    #expect(getFloat(hid, 23 << 16 | 5) == 3)
}

@Test func verticalGestureCarriesItsMotionAndVelocityOnY() {
    let bytes = DockSwipe.bytes(for: DockSwipe.Event(motion: .vertical, phase: .ended, progress: 0, velocity: 1), timestamp: 0)
    #expect(Array(bytes[60..<62]) == [2, 0])
    #expect(Array(bytes[84..<92]) == [0, 0, 0, 0, 0, 0, 1, 0])
}

@Test func quickFlickCommitsAfterAShortMove() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (480, 250), (450, 250), (420, 250)])
    #expect(lift(&swipe) == [.committed(.horizontal, direction: 1)])
}

@Test func slowShortMoveCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [(500, 250), (480, 250), (450, 250), (420, 250)], step: 0.2)
    #expect(lift(&swipe) == [.cancelled(.horizontal, direction: 1)])
}
