import CoreGraphics
import Testing
@testable import NativeTouch

private func finger(_ id: Int, _ x: Double, _ y: Double) -> Finger { Finger(id: id, point: CGPoint(x: x, y: y)) }

@Test func tapGivesThePointWhereTheFingerLanded() {
    var detector = TapDetector()
    #expect(detector.update([finger(0, 10, 10)]) == nil)
    #expect(detector.update([finger(0, 12, 10)]) == nil)
    #expect(detector.update([]) == CGPoint(x: 10, y: 10))
}

@Test func dragGivesNoTap() {
    var detector = TapDetector()
    _ = detector.update([finger(0, 10, 10)])
    _ = detector.update([finger(0, 30, 10)])
    #expect(detector.update([]) == nil)
}

@Test func secondFingerCancelsTheTap() {
    var detector = TapDetector()
    _ = detector.update([finger(0, 10, 10)])
    _ = detector.update([finger(0, 10, 10), finger(1, 40, 10)])
    #expect(detector.update([finger(1, 40, 10)]) == nil)
    #expect(detector.update([]) == nil)
}

@Test func cancelForgetsTheTap() {
    var detector = TapDetector()
    _ = detector.update([finger(0, 10, 10)])
    detector.cancel()
    #expect(detector.update([]) == nil)
}

/// Random finger frames go to the detector and to the recognizer of the previous app.
/// Both must find the same taps in the same frames.
@Test(arguments: 0..<200) func findsTheSameTapsAsThePreviousRecognizer(seed: Int) {
    var random = SplitMix(seed: UInt64(seed))
    var detector = TapDetector()
    var reference = ReferenceRecognizer()
    var down: [Int: CGPoint] = [:]
    for frame in 0..<60 {
        for id in 0..<3 {
            switch random.next() % 6 {
            case 0: down[id] = down[id] == nil ? CGPoint(x: Double(random.next() % 200), y: Double(random.next() % 200)) : nil
            case 1, 2:
                if let point = down[id] {
                    // Steps of up to 10 points in either direction cross the 8-point limit in a few frames.
                    let step = Double(random.next() % 21) - 10
                    down[id] = CGPoint(x: point.x + step, y: point.y)
                }
            default: break
            }
        }
        let ids = down.keys.sorted { random.next() % 2 == 0 ? $0 < $1 : $0 > $1 }
        let new = detector.update(ids.map { Finger(id: $0, point: down[$0]!) })
        let old = reference.update(ids.map { ReferenceFinger(id: $0, point: down[$0]!) }).taps
        #expect(old == (new.map { [$0] } ?? []), "seed \(seed) frame \(frame)")
    }
}

/// A small seeded generator, so a failing seed replays the same frames.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// The first finger of a swipe often lands a frame before the others.
@Test func swipeGivesNoTap() {
    var detector = TapDetector()
    #expect(detector.update([finger(0, 500, 500)]) == nil)
    for x in stride(from: 500.0, through: 300, by: -50) {
        #expect(detector.update([finger(0, x, 500), finger(1, x + 30, 500), finger(2, x + 60, 500)]) == nil)
    }
    #expect(detector.update([finger(2, 360, 500)]) == nil)
    #expect(detector.update([]) == nil)
}
