// Finds taps in frames of touching fingers: one finger that lands and lifts within 8 points, with no second finger.
// The Dock needs these taps, because it ignores the touches of the panel.
import CoreGraphics

struct TapDetector {
    private enum State: Equatable {
        case idle
        /// One finger is down and has not moved far. Its lift is a tap.
        case candidate(Finger)
        /// A drag (one id) or a two-finger gesture (two ids). It ends when one of its fingers lifts.
        case tracking(Set<Int>)
        case waitingForAllFingersUp
    }

    // A finger can wobble a little in a tap. A second finger that lands later still cancels the tap.
    static let moveLimit = 8.0

    private var state = State.idle

    /// Returns the point where a tap landed, in the frame where its finger lifts.
    mutating func update(_ fingers: [Finger]) -> CGPoint? {
        switch state {
        case .idle:
            begin(fingers)
        case .candidate(let start):
            if fingers.count >= 2 {
                begin(fingers)
            } else if let finger = fingers.first(where: { $0.id == start.id }) {
                if hypot(finger.point.x - start.point.x, finger.point.y - start.point.y) > Self.moveLimit {
                    state = .tracking([start.id])
                }
            } else {
                state = .idle
                begin(fingers)
                return start.point
            }
        case .tracking(let ids):
            if !ids.isSubset(of: fingers.map(\.id)) { state = fingers.isEmpty ? .idle : .waitingForAllFingersUp }
        case .waitingForAllFingersUp:
            if fingers.isEmpty { state = .idle }
        }
        return nil
    }

    /// Forgets an open gesture without a tap, for example when the panel goes away.
    mutating func cancel() { state = .idle }

    private mutating func begin(_ fingers: [Finger]) {
        if fingers.count >= 2 {
            state = .tracking(Set(fingers.prefix(2).map(\.id)))
        } else if let finger = fingers.first {
            state = .candidate(finger)
        }
    }
}
