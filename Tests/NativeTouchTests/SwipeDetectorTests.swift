import CoreGraphics
import Testing
@testable import NativeTouch

/// Most tests need no clock: all their frames are at time 0, and the last lift ends the sequence.
private extension SwipeDetector {
    mutating func update(_ fingers: [Finger]) -> Swipe? { update(fingers, at: 0) }

    mutating func lift() -> Swipe? {
        if let swipe = update([], at: 0) { return swipe }
        return end(at: SwipeDetector.gap)
    }
}

/// Fingers 0..<count side by side, 30 points apart, with their centroid at the given point.
private func hand(_ count: Int, at x: Double, _ y: Double) -> [Finger] {
    (0..<count).map { Finger(id: $0, point: CGPoint(x: x + Double($0) * 30 - Double(count - 1) * 15, y: y)) }
}

/// Lands a hand at 500, 500, moves it by dx, dy in ten even steps, and lifts it. Returns every swipe on the way.
private func slide(_ detector: inout SwipeDetector, fingers count: Int, by dx: Double, _ dy: Double) -> [Swipe] {
    var swipes: [Swipe] = []
    for step in 0...10 {
        let fraction = Double(step) / 10
        if let swipe = detector.update(hand(count, at: 500 + dx * fraction, 500 + dy * fraction)) { swipes.append(swipe) }
    }
    if let swipe = detector.lift() { swipes.append(swipe) }
    return swipes
}

private let moves: [(Swipe.Direction, dx: Double, dy: Double)] = [(.left, -200, 0), (.right, 200, 0), (.up, 0, -200), (.down, 0, 200)]

private let fingerCounts: [(count: Int, kind: Swipe.FingerCount)] = [(3, .three), (4, .four)]

@Test(arguments: fingerCounts, moves)
func swipeGivesItsFingersAndDirection(fingers: (count: Int, kind: Swipe.FingerCount), move: (Swipe.Direction, dx: Double, dy: Double)) {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: fingers.count, by: move.dx, move.dy) == [Swipe(fingers: fingers.kind, direction: move.0)])
}

@Test func firesAtTheLiftAndNotDuringTheMove() {
    var detector = SwipeDetector()
    #expect(detector.update(hand(3, at: 500, 500)) == nil)
    #expect(detector.update(hand(3, at: 200, 500)) == nil)
    #expect(detector.lift() == Swipe(fingers: .three, direction: .left))
}

@Test func shortMoveGivesNoSwipe() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 3, by: 0, -110).isEmpty)
}

@Test func diagonalMoveGivesNoSwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    _ = detector.update(hand(3, at: 650, 620))
    #expect(detector.lift() == nil)
}

@Test func moveJustDominantEnoughGivesASwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(4, at: 500, 500))
    _ = detector.update(hand(4, at: 500 + 150, 500 + 100))
    #expect(detector.lift() == Swipe(fingers: .four, direction: .right))
}

@Test func twoOrFiveFingersGiveNoSwipe() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 2, by: 300, 0).isEmpty)
    #expect(slide(&detector, fingers: 5, by: 300, 0).isEmpty)
}

@Test func tapsGiveNoSwipe() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 1, by: 0, 0).isEmpty)
    #expect(slide(&detector, fingers: 3, by: 0, 0).isEmpty)
}

/// The fingers spread from the centroid, so the mean step is zero.
@Test func pinchGivesNoSwipe() {
    var detector = SwipeDetector()
    let center = CGPoint(x: 500, y: 500)
    let angles = [0.0, 1.6, 3.1, 4.7]
    for radius in stride(from: 20.0, through: 300, by: 20) {
        let fingers = angles.enumerated().map { id, angle in
            Finger(id: id, point: CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle)))
        }
        #expect(detector.update(fingers) == nil)
    }
    #expect(detector.lift() == nil)
}

/// As on the trackpad, a hand that moves back before it lifts changes nothing.
@Test func moveBackBeforeTheLiftGivesNoSwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    _ = detector.update(hand(3, at: 200, 500))
    _ = detector.update(hand(3, at: 500, 500))
    #expect(detector.lift() == nil)
}

@Test func newSequenceAfterAllFingersLiftCanFireAgain() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 3, by: -200, 0) == [Swipe(fingers: .three, direction: .left)])
    #expect(slide(&detector, fingers: 3, by: -200, 0) == [Swipe(fingers: .three, direction: .left)])
}

@Test func fingerOrderInTheFrameDoesNotMatter() {
    var detector = SwipeDetector()
    _ = detector.update(hand(4, at: 500, 500))
    _ = detector.update(hand(4, at: 500, 400).reversed())
    _ = detector.update([2, 0, 3, 1].map { hand(4, at: 500, 300)[$0] })
    #expect(detector.lift() == Swipe(fingers: .four, direction: .up))
}

@Test func fingersThatLandOneByOneGiveAFourFingerSwipe() {
    var detector = SwipeDetector()
    for count in 1...4 { #expect(detector.update(Array(hand(4, at: 500, 500).prefix(count))) == nil) }
    _ = detector.update(hand(4, at: 500, 700))
    #expect(detector.lift() == Swipe(fingers: .four, direction: .down))
}

/// A hand lands one finger at a time, so the move before the last finger lands is not part of the swipe.
@Test func moveBeforeTheLastFingerLandsDoesNotCount() {
    var detector = SwipeDetector()
    _ = detector.update(Array(hand(3, at: 500, 500).prefix(2)))
    _ = detector.update(Array(hand(3, at: 800, 500).prefix(2)))
    _ = detector.update(hand(3, at: 800, 500))
    #expect(detector.lift() == nil)
}

/// Taken from the tested panel: one finger stays down, the others lift and land again with new IDs,
/// and three fingers are down together only for a moment.
@Test func handThatTheTestedPanelKeepsLosingGivesASwipe() {
    var detector = SwipeDetector()
    let frames: [[(Int, Double)]] = [
        [(0, 400), (1, 340), (2, 300)], [(1, 340), (2, 300)], [(2, 302)], [(0, 420), (2, 310)], [(0, 440), (2, 340)],
        [(2, 360)], [(3, 520), (2, 380)], [(3, 560), (2, 420)], [(3, 600), (2, 460)], [(3, 640), (4, 700), (2, 500)],
        [(3, 680), (2, 540)], [(2, 560)],
    ]
    for frame in frames {
        #expect(detector.update(frame.map { Finger(id: $0.0, point: CGPoint(x: $0.1, y: 500)) }) == nil)
    }
    #expect(detector.lift() == Swipe(fingers: .three, direction: .right))
}

/// One finger that moves alone is a drag, not a swipe.
@Test func oneFingerThatMovesAloneGivesNoSwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    _ = detector.update(Array(hand(3, at: 500, 500).prefix(1)))
    _ = detector.update(Array(hand(3, at: 900, 500).prefix(1)))
    #expect(detector.lift() == nil)
}

/// Taken from the tested panel: all fingers are up for a moment in the middle of an up swipe.
@Test func shortLiftInTheMiddleKeepsTheSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500), at: 0)
    _ = detector.update(hand(3, at: 500, 430), at: 0.05)
    #expect(detector.update([], at: 0.1) == nil)
    #expect(detector.end(at: 0.15) == nil)
    _ = detector.update(hand(3, at: 500, 600), at: 0.2)
    _ = detector.update(hand(3, at: 500, 530), at: 0.25)
    #expect(detector.update([], at: 0.3) == nil)
    #expect(detector.end(at: 0.3 + SwipeDetector.gap) == Swipe(fingers: .three, direction: .up))
}

@Test func fingerAfterTheGapEndsTheSequenceFirst() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500), at: 0)
    _ = detector.update(hand(3, at: 200, 500), at: 0.1)
    _ = detector.update([], at: 0.2)
    #expect(detector.update(hand(3, at: 500, 500), at: 0.5) == Swipe(fingers: .three, direction: .left))
    _ = detector.update(hand(3, at: 520, 500), at: 0.55)
    #expect(detector.update([], at: 0.6) == nil)
    #expect(detector.end(at: 1) == nil)
}

@Test func endBeforeTheGapGivesNothing() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500), at: 0)
    _ = detector.update(hand(3, at: 200, 500), at: 0.1)
    _ = detector.update([], at: 0.2)
    #expect(detector.end(at: 0.2 + SwipeDetector.gap / 2) == nil)
    #expect(detector.end(at: 0.2 + SwipeDetector.gap) == Swipe(fingers: .three, direction: .left))
}

@Test func cancelForgetsTheSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    _ = detector.update(hand(3, at: 200, 500))
    detector.cancel()
    #expect(detector.lift() == nil)
}
