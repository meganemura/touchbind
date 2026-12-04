// Finds three- and four-finger swipes in frames of touching fingers, at most one for each touch sequence.
// It knows nothing about the trackpad settings or the shortcuts. `GestureSettings` decides what a swipe does.
import CoreGraphics

struct Swipe: Equatable {
    enum FingerCount: Equatable, Sendable { case three, four }
    /// On the screen, so up is toward the menu bar.
    enum Direction: Equatable, Sendable { case left, right, up, down }

    let fingers: FingerCount
    let direction: Direction
}

/// A sequence starts when the third finger lands. A finger that lands later and before the swipe fires
/// starts the sequence again with the new fingers, because the fingers of a four-finger swipe seldom land in the same frame.
/// A lift before the swipe fires, or a fifth finger, ends the sequence without a swipe.
/// The direction is decided once, when the centroid first moves past `distance` on one axis.
/// A diagonal move at that point gives no swipe, even if the fingers turn to one axis later.
struct SwipeDetector {
    private enum State: Equatable {
        /// Fewer than three fingers have been down together since all fingers were up.
        case idle
        case tracking(Set<Int>, start: CGPoint)
        case waitingForAllFingersUp
    }

    // In points of the global display space. On the tested panel this is about 2 cm, which a short
    // swipe passes and a tap or a resting hand does not.
    static let distance = 120.0
    // How many times longer the move on the main axis must be than the move on the other axis.
    static let dominance = 1.5

    private var state = State.idle

    /// Returns a swipe in the frame where its fingers first move far enough.
    mutating func update(_ fingers: [Finger]) -> Swipe? {
        switch state {
        case .idle:
            begin(fingers)
        case .tracking(let ids, let start):
            let down = Set(fingers.map(\.id))
            if down == ids {
                let center = centroid(of: fingers)
                return decide(ids.count, move: CGVector(dx: center.x - start.x, dy: center.y - start.y))
            } else if ids.isSubset(of: down) {
                begin(fingers)
            } else {
                state = fingers.isEmpty ? .idle : .waitingForAllFingersUp
            }
        case .waitingForAllFingersUp:
            if fingers.isEmpty { state = .idle }
        }
        return nil
    }

    /// Forgets an open sequence without a swipe, for example when the panel goes away.
    mutating func cancel() { state = .idle }

    private mutating func begin(_ fingers: [Finger]) {
        switch fingers.count {
        case 0...2: state = .idle
        case 3, 4: state = .tracking(Set(fingers.map(\.id)), start: centroid(of: fingers))
        default: state = .waitingForAllFingersUp
        }
    }

    private mutating func decide(_ count: Int, move: CGVector) -> Swipe? {
        let major = max(abs(move.dx), abs(move.dy))
        guard major > Self.distance else { return nil }
        state = .waitingForAllFingersUp
        guard major >= Self.dominance * min(abs(move.dx), abs(move.dy)) else { return nil }
        let direction: Swipe.Direction = abs(move.dx) > abs(move.dy)
            ? (move.dx < 0 ? .left : .right)
            : (move.dy < 0 ? .up : .down)
        return Swipe(fingers: count == 3 ? .three : .four, direction: direction)
    }

    private func centroid(of fingers: [Finger]) -> CGPoint {
        let count = Double(fingers.count)
        return CGPoint(x: fingers.map(\.point.x).reduce(0, +) / count, y: fingers.map(\.point.y).reduce(0, +) / count)
    }
}

