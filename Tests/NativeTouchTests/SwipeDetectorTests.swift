import CoreGraphics
import Testing
@testable import NativeTouch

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
    if let swipe = detector.update([]) { swipes.append(swipe) }
    return swipes
}

private let moves: [(Swipe.Direction, dx: Double, dy: Double)] = [(.left, -200, 0), (.right, 200, 0), (.up, 0, -200), (.down, 0, 200)]

private let fingerCounts: [(count: Int, kind: Swipe.FingerCount)] = [(3, .three), (4, .four)]

@Test(arguments: fingerCounts, moves)
func swipeGivesItsFingersAndDirection(fingers: (count: Int, kind: Swipe.FingerCount), move: (Swipe.Direction, dx: Double, dy: Double)) {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: fingers.count, by: move.dx, move.dy) == [Swipe(fingers: fingers.kind, direction: move.0)])
}

@Test func firesDuringTheMoveAndNotAtTheLift() {
    var detector = SwipeDetector()
    #expect(detector.update(hand(3, at: 500, 500)) == nil)
    #expect(detector.update(hand(3, at: 500 - SwipeDetector.distance, 500)) == nil)
    #expect(detector.update(hand(3, at: 499 - SwipeDetector.distance, 500)) == Swipe(fingers: .three, direction: .left))
}

@Test func shortMoveGivesNoSwipe() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 3, by: 0, -110).isEmpty)
}

@Test func diagonalMoveGivesNoSwipeEvenIfItTurnsLater() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    #expect(detector.update(hand(3, at: 630, 600)) == nil)
    #expect(detector.update(hand(3, at: 900, 600)) == nil)
    #expect(detector.update([]) == nil)
}

@Test func moveJustDominantEnoughGivesASwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(4, at: 500, 500))
    #expect(detector.update(hand(4, at: 500 + 150, 500 + 100)) == Swipe(fingers: .four, direction: .right))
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

/// The fingers spread from the centroid, so the centroid stays.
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
}

@Test func firesOnceForEachSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    #expect(detector.update(hand(3, at: 300, 500)) == Swipe(fingers: .three, direction: .left))
    #expect(detector.update(hand(3, at: 100, 500)) == nil)
    #expect(detector.update(hand(3, at: 500, 500)) == nil)
    #expect(detector.update(hand(3, at: 900, 500)) == nil)
}

@Test func newSequenceAfterAllFingersLiftCanFireAgain() {
    var detector = SwipeDetector()
    #expect(slide(&detector, fingers: 3, by: -200, 0) == [Swipe(fingers: .three, direction: .left)])
    #expect(slide(&detector, fingers: 3, by: -200, 0) == [Swipe(fingers: .three, direction: .left)])
}

@Test func fingerOrderInTheFrameDoesNotMatter() {
    var detector = SwipeDetector()
    _ = detector.update(hand(4, at: 500, 500))
    #expect(detector.update(hand(4, at: 500, 400).reversed()) == nil)
    #expect(detector.update([2, 0, 3, 1].map { hand(4, at: 500, 300)[$0] }) == Swipe(fingers: .four, direction: .up))
}

@Test func fingersThatLandOneByOneGiveAFourFingerSwipe() {
    var detector = SwipeDetector()
    for count in 1...4 { #expect(detector.update(Array(hand(4, at: 500, 500).prefix(count))) == nil) }
    #expect(detector.update(hand(4, at: 500, 700)) == Swipe(fingers: .four, direction: .down))
}

@Test func fourthFingerAfterTheSwipeChangesNothing() {
    var detector = SwipeDetector()
    _ = detector.update(Array(hand(4, at: 500, 500).prefix(3)))
    #expect(detector.update(Array(hand(4, at: 700, 500).prefix(3))) == Swipe(fingers: .three, direction: .right))
    #expect(detector.update(hand(4, at: 700, 500)) == nil)
    #expect(detector.update(hand(4, at: 900, 500)) == nil)
}

/// The tested panel drops one contact of a moving hand for a few frames.
@Test func droppedFingerKeepsTheSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    #expect(detector.update(Array(hand(3, at: 560, 500).prefix(2))) == nil)
    #expect(detector.update(hand(3, at: 600, 500)) == nil)
    #expect(detector.update(Array(hand(3, at: 700, 500).prefix(2))) == Swipe(fingers: .three, direction: .right))
}

@Test func fingerThatComesBackWithANewIDDoesNotMoveTheSwipe() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    let back = hand(3, at: 500, 500).dropLast() + [Finger(id: 9, point: CGPoint(x: 100, y: 500))]
    #expect(detector.update(Array(back)) == nil)
    #expect(detector.update(hand(3, at: 300, 500)) == Swipe(fingers: .three, direction: .left))
}

@Test func twoLiftedFingersEndTheSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(4, at: 500, 500))
    #expect(detector.update(Array(hand(4, at: 500, 500).prefix(2))) == nil)
    #expect(detector.update(hand(4, at: 800, 500)) == nil)
}

@Test func cancelForgetsTheSequence() {
    var detector = SwipeDetector()
    _ = detector.update(hand(3, at: 500, 500))
    detector.cancel()
    #expect(detector.update(hand(3, at: 200, 500)) == nil)
}
