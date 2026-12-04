// Follows a horizontal three- or four-finger swipe while the hand moves, so the Space can move with it as on the trackpad.
// It reads the hand the same way as `SwipeDetector`: the most fingers down together, the mean step of the fingers
// that stay down, and a short lift that does not end the sequence. It knows nothing about the Dock events.
import CoreGraphics

struct LiveSwipe {
    /// The values are in Spaces, positive toward the Space on the right. A move of the whole panel width is one Space.
    enum Output: Equatable {
        case began(direction: Double)
        case changed(Double)
        case committed(direction: Double)
        case cancelled(direction: Double)
    }

    private enum State: Equatable {
        case idle
        case touching(peak: Int, last: [Int: CGPoint], move: CGVector, direction: Double?)
        case lifted(peak: Int, move: CGVector, direction: Double?, at: Double)
    }

    // In points. A hand that rests or taps moves less than this.
    static let startDistance = 20.0
    // The part of a Space that a hand must move for the Space to change when it lifts.
    static let commitFraction = 0.25

    private var state = State.idle

    /// `width` is the width of the panel in points. `fingerCounts` are the counts that move between Spaces
    /// in the trackpad settings.
    mutating func update(_ fingers: [Finger], at time: Double, width: Double, fingerCounts: Set<Int>) -> [Output] {
        let positions = Dictionary(fingers.map { ($0.id, $0.point) }, uniquingKeysWith: { first, _ in first })
        switch state {
        case .idle:
            if !fingers.isEmpty { state = .touching(peak: fingers.count, last: positions, move: .zero, direction: nil) }
            return []
        case .lifted(let peak, let move, let direction, let liftTime):
            guard !fingers.isEmpty else { return [] }
            if time - liftTime > SwipeDetector.gap {
                state = .touching(peak: fingers.count, last: positions, move: .zero, direction: nil)
                return Self.finish(move: move, direction: direction, width: width)
            }
            state = .touching(peak: peak, last: positions, move: move, direction: direction)
            return []
        case .touching(var peak, let last, var move, var direction):
            if fingers.isEmpty {
                state = .lifted(peak: peak, move: move, direction: direction, at: time)
                return []
            }
            if fingers.count > peak, direction == nil {
                state = .touching(peak: fingers.count, last: positions, move: .zero, direction: nil)
                return []
            }
            peak = max(peak, fingers.count)
            let steps = positions.compactMap { id, point in last[id].map { CGVector(dx: point.x - $0.x, dy: point.y - $0.y) } }
            if steps.count >= 2 {
                let count = Double(steps.count)
                move.dx += steps.map(\.dx).reduce(0, +) / count
                move.dy += steps.map(\.dy).reduce(0, +) / count
            }
            var outputs: [Output] = []
            if direction == nil, fingerCounts.contains(peak), abs(move.dx) > Self.startDistance,
               abs(move.dx) >= SwipeDetector.dominance * abs(move.dy) {
                let began: Double = move.dx < 0 ? 1 : -1
                direction = began
                outputs.append(.began(direction: began))
            }
            if direction != nil, steps.count >= 2 { outputs.append(.changed(-move.dx / width)) }
            state = .touching(peak: peak, last: positions, move: move, direction: direction)
            return outputs
        }
    }

    /// Ends a sequence whose last lift is `gap` or more before the time. A timer calls it, as for `SwipeDetector`.
    mutating func end(at time: Double, width: Double) -> [Output] {
        guard case .lifted(_, let move, let direction, let liftTime) = state, time - liftTime >= SwipeDetector.gap else { return [] }
        state = .idle
        return Self.finish(move: move, direction: direction, width: width)
    }

    /// True while a swipe that began has not ended.
    var isLive: Bool {
        switch state {
        case .touching(_, _, _, let direction), .lifted(_, _, let direction, _): direction != nil
        case .idle: false
        }
    }

    mutating func cancel() { state = .idle }

    private static func finish(move: CGVector, direction: Double?, width: Double) -> [Output] {
        guard let direction else { return [] }
        let spaces = -move.dx / width
        if abs(spaces) >= commitFraction { return [.committed(direction: spaces < 0 ? -1 : 1)] }
        return [.cancelled(direction: direction)]
    }
}

extension DockSwipe {
    // The smallest step of 16.16 fixed point. The Dock reads the direction from its sign.
    private static let epsilon = 1.0 / 65536
    // The speed that FasterSwiper gives a commit with the normal animation, for two Spaces.
    private static let commitVelocity = 16.0

    /// With natural scrolling, which is the default, the Dock takes the opposite sign.
    static func event(for output: LiveSwipe.Output, naturalScrolling: Bool) -> Event {
        let sign = naturalScrolling ? -1.0 : 1.0
        return switch output {
        case .began(let direction): Event(phase: .began, progress: epsilon * direction * sign, velocity: 0)
        case .changed(let spaces): Event(phase: .changed, progress: spaces * sign, velocity: 0)
        case .committed(let direction): Event(phase: .ended, progress: epsilon * direction * sign, velocity: commitVelocity * direction * sign)
        case .cancelled(let direction): Event(phase: .cancelled, progress: -epsilon * direction * sign, velocity: epsilon * direction * sign)
        }
    }
}
