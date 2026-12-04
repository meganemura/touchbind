// Follows a three- or four-finger swipe while the hand moves, so a Space or Mission Control can move with it
// as on the trackpad. It reads the hand the same way as `SwipeDetector`: the most fingers down together,
// the mean step of the fingers that stay down, and a short lift that does not end the sequence.
// It knows nothing about the Dock events.
import CoreGraphics

struct LiveSwipe {
    enum Axis: Equatable { case horizontal, vertical }

    /// The finger counts that the trackpad settings give to each kind of swipe.
    struct FingerCounts: Equatable {
        var horizontal: Set<Int> = []
        var up: Set<Int> = []
        var down: Set<Int> = []
    }

    /// Horizontal values are in Spaces, positive toward the Space on the right. A move of `spaceWidth` of the panel is one Space.
    /// Vertical values are positive up, toward Mission Control, and 1 is fully open after a move of `openHeight` of the panel.
    /// A direction is 1 or -1.
    enum Output: Equatable {
        case began(Axis, direction: Double)
        case changed(Axis, Double)
        case committed(Axis, direction: Double)
        case cancelled(Axis, direction: Double)
    }

    private struct Started: Equatable {
        let axis: Axis
        let direction: Double
        /// The values of the last `flickWindow` seconds, for the speed at the lift.
        var recent: [(time: Double, value: Double)] = []

        static func == (a: Started, b: Started) -> Bool {
            a.axis == b.axis && a.direction == b.direction && a.recent.elementsEqual(b.recent) { $0 == $1 }
        }
    }

    private enum State: Equatable {
        case idle
        case touching(peak: Int, last: [Int: CGPoint], move: CGVector, started: Started?)
        case lifted(peak: Int, move: CGVector, started: Started?, at: Double)
    }

    // In points. A hand that rests or taps moves less than this.
    static let startDistance = 20.0
    // The part of a Space, or of Mission Control, that a hand must move for it to stay when the hand lifts.
    static let commitFraction = 0.25
    // The panel is wider than it is tall, and a swipe up on it is short, so Mission Control opens fully
    // after a fifth of the panel height.
    static let openHeight = 0.2
    // The panel is much wider than a trackpad, so half of its width moves one Space.
    static let spaceWidth = 0.5
    // In seconds, and in values for each second. A flick of the hand gives more than this speed at the lift.
    static let flickWindow = 0.1
    static let flickSpeed = 1.0

    private var state = State.idle

    /// `size` is the size of the panel in points.
    mutating func update(_ fingers: [Finger], at time: Double, size: CGSize, fingerCounts: FingerCounts) -> [Output] {
        let positions = Dictionary(fingers.map { ($0.id, $0.point) }, uniquingKeysWith: { first, _ in first })
        switch state {
        case .idle:
            if !fingers.isEmpty { state = .touching(peak: fingers.count, last: positions, move: .zero, started: nil) }
            return []
        case .lifted(let peak, let move, let started, let liftTime):
            guard !fingers.isEmpty else { return [] }
            if time - liftTime > SwipeDetector.gap {
                state = .touching(peak: fingers.count, last: positions, move: .zero, started: nil)
                return Self.finish(move: move, started: started, size: size)
            }
            state = .touching(peak: max(peak, fingers.count), last: positions, move: move, started: started)
            return []
        case .touching(var peak, let last, var move, var started):
            if fingers.isEmpty {
                state = .lifted(peak: peak, move: move, started: started, at: time)
                return []
            }
            if fingers.count > peak, started == nil {
                state = .touching(peak: fingers.count, last: positions, move: .zero, started: nil)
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
            if started == nil, let start = Self.start(move: move, peak: peak, fingerCounts: fingerCounts) {
                started = start
                outputs.append(.began(start.axis, direction: start.direction))
            }
            if var swipe = started, steps.count >= 2 {
                let value = Self.value(of: move, on: swipe.axis, size: size)
                swipe.recent = swipe.recent.filter { time - $0.time <= Self.flickWindow } + [(time, value)]
                started = swipe
                outputs.append(.changed(swipe.axis, value))
            }
            state = .touching(peak: peak, last: positions, move: move, started: started)
            return outputs
        }
    }

    /// Ends a sequence whose last lift is `gap` or more before the time. A timer calls it, as for `SwipeDetector`.
    mutating func end(at time: Double, size: CGSize) -> [Output] {
        guard case .lifted(_, let move, let started, let liftTime) = state, time - liftTime >= SwipeDetector.gap else { return [] }
        state = .idle
        return Self.finish(move: move, started: started, size: size)
    }

    /// The swipe that began and has not ended.
    var live: (axis: Axis, direction: Double)? {
        switch state {
        case .touching(_, _, _, let started), .lifted(_, _, let started, _): started.map { ($0.axis, $0.direction) }
        case .idle: nil
        }
    }

    mutating func cancel() { state = .idle }

    private static func start(move: CGVector, peak: Int, fingerCounts: FingerCounts) -> Started? {
        let (dx, dy) = (abs(move.dx), abs(move.dy))
        if dx > startDistance, dx >= SwipeDetector.dominance * dy, fingerCounts.horizontal.contains(peak) {
            return Started(axis: .horizontal, direction: move.dx < 0 ? 1 : -1)
        }
        if dy > startDistance, dy >= SwipeDetector.dominance * dx {
            let up = move.dy < 0
            if (up ? fingerCounts.up : fingerCounts.down).contains(peak) { return Started(axis: .vertical, direction: up ? 1 : -1) }
        }
        return nil
    }

    private static func value(of move: CGVector, on axis: Axis, size: CGSize) -> Double {
        switch axis {
        case .horizontal: -move.dx / (size.width * spaceWidth)
        case .vertical: -move.dy / (size.height * openHeight)
        }
    }

    private static func speed(of recent: [(time: Double, value: Double)]) -> Double {
        guard let first = recent.first, let last = recent.last, last.time > first.time else { return 0 }
        return (last.value - first.value) / (last.time - first.time)
    }

    private static func finish(move: CGVector, started: Started?, size: CGSize) -> [Output] {
        guard let started else { return [] }
        let value = value(of: move, on: started.axis, size: size)
        // A hand that went past the start the other way takes the swipe back.
        let toward = value * started.direction
        // A quick flick at the lift carries the Space on, as the inertia of a trackpad swipe does.
        if toward >= commitFraction || (toward > 0 && speed(of: started.recent) * started.direction >= flickSpeed) {
            return [.committed(started.axis, direction: started.direction)]
        }
        return [.cancelled(started.axis, direction: started.direction)]
    }
}

extension DockSwipe {
    // The smallest step of 16.16 fixed point. The Dock reads the direction from its sign.
    private static let epsilon = 1.0 / 65536
    // The speed that FasterSwiper gives a commit with the normal animation, for two Spaces.
    private static let commitVelocity = 16.0

    /// With natural scrolling, which is the default, the Dock takes the opposite sign for a horizontal swipe.
    static func event(for output: LiveSwipe.Output, naturalScrolling: Bool) -> Event {
        func sign(_ axis: LiveSwipe.Axis) -> Double { axis == .horizontal && naturalScrolling ? -1 : 1 }
        return switch output {
        case .began(let axis, let direction):
            Event(motion: axis, phase: .began, progress: epsilon * direction * sign(axis), velocity: 0)
        case .changed(let axis, let value):
            Event(motion: axis, phase: .changed, progress: value * sign(axis), velocity: 0)
        case .committed(let axis, let direction):
            Event(motion: axis, phase: .ended, progress: epsilon * direction * sign(axis), velocity: commitVelocity * direction * sign(axis))
        case .cancelled(let axis, let direction):
            Event(motion: axis, phase: .cancelled, progress: -epsilon * direction * sign(axis), velocity: epsilon * direction * sign(axis))
        }
    }
}
