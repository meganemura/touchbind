// The gesture recognizer of the previous app, kept unchanged as the reference for tap detection.
// The app no longer posts pointer events, so only the taps of its output matter here.
import CoreGraphics

struct ReferenceFinger: Equatable {
    let id: Int
    let point: CGPoint

    init(id: Int, point: CGPoint) {
        self.id = id
        self.point = point
    }
}

enum PointerAction: Equatable {
    case move(CGPoint)
    case press(CGPoint)
    case drag(CGPoint)
    case release(CGPoint)
    case scrollBegan(CGPoint)
    case scroll(at: CGPoint, by: CGVector)
    case scrollEnded(CGPoint)
    case finished
}

struct ReferenceRecognizer {
    private enum State {
        case idle
        case undecided(ReferenceFinger)
        case dragging(ReferenceFinger)
        case twoFingers(Set<Int>, centroid: CGPoint)
        case scrolling(Set<Int>, centroid: CGPoint, anchor: CGPoint)
        case waitingForAllFingersUp
    }

    // The button stays up inside this distance, so the second finger of a scroll can land late
    // and not leave a click or a drag behind.
    static let dragThreshold = 8.0
    static let scrollThreshold = 4.0

    private var state = State.idle

    init() {}

    mutating func update(_ fingers: [ReferenceFinger]) -> [PointerAction] {
        switch state {
        case .idle:
            return begin(fingers)

        case .undecided(let start):
            if fingers.count >= 2 { return startTwoFingers(fingers) }
            guard let finger = fingers.first(where: { $0.id == start.id }) else {
                state = .idle
                return [.press(start.point), .release(start.point), .finished] + begin(fingers)
            }
            guard distance(start.point, finger.point) > Self.dragThreshold else { return [] }
            state = .dragging(finger)
            return [.press(start.point), .drag(finger.point)]

        case .dragging(let last):
            guard let finger = fingers.first(where: { $0.id == last.id }) else {
                state = fingers.isEmpty ? .idle : .waitingForAllFingersUp
                return [.release(last.point), .finished]
            }
            guard finger != last else { return [] }
            state = .dragging(finger)
            return [.drag(finger.point)]

        case .twoFingers(let ids, let start):
            guard let now = centroid(of: ids, in: fingers) else {
                state = fingers.isEmpty ? .idle : .waitingForAllFingersUp
                return [.finished]
            }
            guard distance(start, now) > Self.scrollThreshold else { return [] }
            state = .scrolling(ids, centroid: now, anchor: start)
            return [.scrollBegan(start), .scroll(at: start, by: vector(start, now))]

        case .scrolling(let ids, let last, let anchor):
            guard let now = centroid(of: ids, in: fingers) else {
                state = fingers.isEmpty ? .idle : .waitingForAllFingersUp
                return [.scrollEnded(anchor), .finished]
            }
            guard now != last else { return [] }
            state = .scrolling(ids, centroid: now, anchor: anchor)
            return [.scroll(at: anchor, by: vector(last, now))]

        case .waitingForAllFingersUp:
            if fingers.isEmpty { state = .idle }
            return []
        }
    }

    /// Ends an open gesture without a click, for example when the panel goes away.
    mutating func cancel() -> [PointerAction] {
        defer { state = .idle }
        switch state {
        case .idle, .waitingForAllFingersUp: return []
        case .undecided, .twoFingers: return [.finished]
        case .dragging(let last): return [.release(last.point), .finished]
        case .scrolling(_, _, let anchor): return [.scrollEnded(anchor), .finished]
        }
    }

    private mutating func begin(_ fingers: [ReferenceFinger]) -> [PointerAction] {
        if fingers.count >= 2 { return startTwoFingers(fingers) }
        guard let finger = fingers.first else { return [] }
        state = .undecided(finger)
        return [.move(finger.point)]
    }

    private mutating func startTwoFingers(_ fingers: [ReferenceFinger]) -> [PointerAction] {
        let ids = Set(fingers.prefix(2).map(\.id))
        guard let center = centroid(of: ids, in: fingers) else { return [] }
        state = .twoFingers(ids, centroid: center)
        return [.move(center)]
    }

    private func centroid(of ids: Set<Int>, in fingers: [ReferenceFinger]) -> CGPoint? {
        let tracked = fingers.filter { ids.contains($0.id) }
        guard tracked.count == 2 else { return nil }
        return CGPoint(x: (tracked[0].point.x + tracked[1].point.x) / 2,
                       y: (tracked[0].point.y + tracked[1].point.y) / 2)
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(b.x - a.x, b.y - a.y) }
    private func vector(_ a: CGPoint, _ b: CGPoint) -> CGVector { CGVector(dx: b.x - a.x, dy: b.y - a.y) }
}

extension Array where Element == PointerAction {
    /// Points where a finger touched and lifted without a move. A drag and a scroll give none.
    var taps: [CGPoint] {
        zip(self, dropFirst()).compactMap { pair in
            guard case (.press(let down), .release(let up)) = pair, down == up else { return nil }
            return down
        }
    }
}
