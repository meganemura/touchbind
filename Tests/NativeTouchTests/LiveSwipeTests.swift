import CoreGraphics
import Foundation
import Testing
@testable import NativeTouch

private let width = 1000.0
private let both: Set<Int> = [3, 4]

private func hand(_ count: Int, at x: Double, _ y: Double = 500) -> [Finger] {
    (0..<count).map { Finger(id: $0, point: CGPoint(x: x + Double($0) * 30, y: y)) }
}

/// Moves a hand in steps 10 ms apart and returns every output.
private func move(_ swipe: inout LiveSwipe, _ count: Int, through xs: [Double], from start: Double = 0,
                  fingerCounts: Set<Int> = both) -> [LiveSwipe.Output] {
    xs.enumerated().flatMap { index, x in
        swipe.update(hand(count, at: x), at: start + Double(index) * 0.01, width: width, fingerCounts: fingerCounts)
    }
}

@Test func leftMoveBeginsTowardTheRightSpaceAndFollowsTheHand() {
    var swipe = LiveSwipe()
    #expect(move(&swipe, 3, through: [500, 490, 470, 400]) == [
        .began(direction: 1), .changed(0.03), .changed(0.1),
    ])
}

@Test func liftAfterAQuarterSpaceCommits() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [500, 450, 300, 200])
    #expect(swipe.update([], at: 1, width: width, fingerCounts: both) == [])
    #expect(swipe.end(at: 2, width: width) == [.committed(direction: 1)])
}

@Test func shortMoveCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [500, 600, 650])
    _ = swipe.update([], at: 1, width: width, fingerCounts: both)
    #expect(swipe.end(at: 2, width: width) == [.cancelled(direction: -1)])
}

@Test func handThatMovesBackCancels() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [500, 300, 480])
    _ = swipe.update([], at: 1, width: width, fingerCounts: both)
    #expect(swipe.end(at: 2, width: width) == [.cancelled(direction: 1)])
}

@Test func fingerCountThatTheSettingsDoNotUseGivesNothing() {
    var swipe = LiveSwipe()
    #expect(move(&swipe, 3, through: [500, 300], fingerCounts: [4]).isEmpty)
    #expect(!swipe.isLive)
}

@Test func verticalMoveGivesNothing() {
    var swipe = LiveSwipe()
    #expect((0..<5).flatMap { swipe.update(hand(3, at: 500, 500 - Double($0) * 50), at: Double($0) * 0.01, width: width, fingerCounts: both) }.isEmpty)
}

@Test func shortLiftKeepsTheSwipe() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [500, 450])
    _ = swipe.update([], at: 0.1, width: width, fingerCounts: both)
    #expect(swipe.end(at: 0.15, width: width).isEmpty)
    #expect(move(&swipe, 3, through: [450, 350], from: 0.2) == [.changed(0.15)])
    #expect(swipe.isLive)
}

@Test func fingerAfterTheGapEndsTheSwipeFirst() {
    var swipe = LiveSwipe()
    _ = move(&swipe, 3, through: [500, 200])
    _ = swipe.update([], at: 0.1, width: width, fingerCounts: both)
    #expect(swipe.update(hand(3, at: 500), at: 0.5, width: width, fingerCounts: both) == [.committed(direction: 1)])
}

@Test func naturalScrollingTurnsTheSignOfTheDockEvents() {
    #expect(DockSwipe.event(for: .changed(0.5), naturalScrolling: true) == DockSwipe.Event(phase: .changed, progress: -0.5, velocity: 0))
    #expect(DockSwipe.event(for: .changed(0.5), naturalScrolling: false) == DockSwipe.Event(phase: .changed, progress: 0.5, velocity: 0))
    #expect(DockSwipe.event(for: .committed(direction: 1), naturalScrolling: false).velocity > 0)
    #expect(DockSwipe.event(for: .cancelled(direction: 1), naturalScrolling: false).progress < 0)
}

@Test func gestureBytesHaveTheLayoutOfMacOS27() {
    let bytes = DockSwipe.bytes(for: DockSwipe.Event(phase: .changed, progress: 0.5, velocity: 0), timestamp: 7)
    #expect(bytes.count == 68)
    #expect(bytes[0] == 7 && bytes[24] == 1)
    #expect(Array(bytes[28..<36]) == [40, 0, 0, 0, 23, 0, 0, 0])
    #expect(bytes[39] == 2)
    #expect(Array(bytes[60..<64]) == [1, 0, 3, 0])
    #expect(Array(bytes[64..<68]) == [0, 0x80, 0, 0])
}

@Test func endedGestureHasAVelocity() {
    let bytes = DockSwipe.bytes(for: DockSwipe.Event(phase: .ended, progress: 0, velocity: -2), timestamp: 0)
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
    let event = try #require(DockSwipe.cgEvent(for: DockSwipe.Event(phase: .changed, progress: 0.5, velocity: 0)))
    let hid = try #require(copy(event)?.takeRetainedValue())
    #expect(getType(hid) == 23)
    // A field of a fluid touch gesture is its type shifted left by 16, plus 1 for the motion, 2 for the progress, 5 for the flavor.
    #expect(getFloat(hid, 23 << 16 | 1) == 1)
    #expect(getFloat(hid, 23 << 16 | 2) == 0.5)
    #expect(getFloat(hid, 23 << 16 | 5) == 3)
}
