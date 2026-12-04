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

/// A sequence runs from the first finger down to the last finger up, and gives at most one swipe, when it ends.
/// The tested panel loses the fingers of a moving hand again and again. Often only one or two of three fingers
/// stay down, and a finger that comes back has a new ID. So the count of a swipe is the most fingers that were down together,
/// and the move adds up the mean step of the fingers that stay down from one frame to the next, while two or more are down.
/// The move starts again when more fingers are down together than before, because a hand lands one finger at a time.
/// A diagonal move, a move shorter than `distance`, or a fifth finger gives no swipe.
struct SwipeDetector {
    private enum State: Equatable {
        case idle
        /// The most fingers down together, where the fingers were in the last frame, and the move since the peak.
        case tracking(peak: Int, last: [Int: CGPoint], move: CGVector)
    }

    // In points of the global display space. On the tested panel this is about 2 cm, which a short
    // swipe passes and a tap or a resting hand does not.
    static let distance = 120.0
    // How many times longer the move on the main axis must be than the move on the other axis.
    static let dominance = 1.5

    private var state = State.idle

    /// Returns a swipe in the frame where the last finger lifts.
    mutating func update(_ fingers: [Finger]) -> Swipe? {
        let positions = Dictionary(fingers.map { ($0.id, $0.point) }, uniquingKeysWith: { first, _ in first })
        switch state {
        case .idle:
            if !fingers.isEmpty { state = .tracking(peak: fingers.count, last: positions, move: .zero) }
            return nil
        case .tracking(let peak, let last, let move):
            if fingers.isEmpty {
                state = .idle
                return Self.swipe(peak, move: move)
            }
            if fingers.count > peak {
                state = .tracking(peak: fingers.count, last: positions, move: .zero)
                return nil
            }
            let steps = positions.compactMap { id, point in last[id].map { CGVector(dx: point.x - $0.x, dy: point.y - $0.y) } }
            guard steps.count >= 2 else {
                state = .tracking(peak: peak, last: positions, move: move)
                return nil
            }
            let count = Double(steps.count)
            state = .tracking(peak: peak, last: positions, move: CGVector(dx: move.dx + steps.map(\.dx).reduce(0, +) / count,
                                                                         dy: move.dy + steps.map(\.dy).reduce(0, +) / count))
            return nil
        }
    }

    /// Forgets an open sequence without a swipe, for example when the panel goes away.
    mutating func cancel() { state = .idle }

    private static func swipe(_ peak: Int, move: CGVector) -> Swipe? {
        guard peak == 3 || peak == 4 else { return nil }
        let major = max(abs(move.dx), abs(move.dy))
        guard major > distance, major >= dominance * min(abs(move.dx), abs(move.dy)) else { return nil }
        let direction: Swipe.Direction = abs(move.dx) > abs(move.dy)
            ? (move.dx < 0 ? .left : .right)
            : (move.dy < 0 ? .up : .down)
        return Swipe(fingers: peak == 3 ? .three : .four, direction: direction)
    }
}
