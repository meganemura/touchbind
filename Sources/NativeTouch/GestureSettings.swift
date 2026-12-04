// What a swipe does, from the trackpad settings of the person. TouchBind has no gesture settings of its own.
// It only reads the defaults and never writes them. The swipe to the previous page is out of scope.
import Foundation

enum GestureAction: Equatable {
    case spaceLeft
    case spaceRight
    case missionControl
    case appExpose
}

struct GestureSettings: Equatable {
    /// The raw values are those of the trackpad defaults.
    enum HorizontalSwipe: Int {
        case off = 0
        case pages = 1
        case spaces = 2
    }

    enum VerticalSwipe: Int {
        case off = 0
        /// Up opens Mission Control and down opens App Exposé.
        case missionControl = 2
    }

    struct Swipes: Equatable {
        var horizontal: HorizontalSwipe
        var vertical: VerticalSwipe
    }

    var threeFingers: Swipes
    var fourFingers: Swipes
    var missionControlEnabled: Bool
    var appExposeEnabled: Bool

    /// The finger counts whose horizontal swipe moves between Spaces.
    var spaceSwipeFingerCounts: Set<Int> {
        Set([(3, threeFingers), (4, fourFingers)].filter { $0.1.horizontal == .spaces }.map(\.0))
    }

    /// The finger counts of the swipes that `LiveSwipe` follows.
    var liveFingerCounts: LiveSwipe.FingerCounts {
        let vertical = Set([(3, threeFingers), (4, fourFingers)].filter { $0.1.vertical == .missionControl }.map(\.0))
        return LiveSwipe.FingerCounts(horizontal: spaceSwipeFingerCounts,
                                      up: missionControlEnabled ? vertical : [], down: appExposeEnabled ? vertical : [])
    }

    func action(for swipe: Swipe) -> GestureAction? {
        let swipes = swipe.fingers == .three ? threeFingers : fourFingers
        switch swipe.direction {
        // The next Space comes in from the side that the fingers move away from, as on a trackpad.
        case .left: return swipes.horizontal == .spaces ? .spaceRight : nil
        case .right: return swipes.horizontal == .spaces ? .spaceLeft : nil
        case .up: return swipes.vertical == .missionControl && missionControlEnabled ? .missionControl : nil
        case .down: return swipes.vertical == .missionControl && appExposeEnabled ? .appExpose : nil
        }
    }
}

extension GestureSettings {
    /// A missing key has the value that macOS uses for it. The trackpad driver sets all four swipes to 2,
    /// and the Dock turns on the Mission Control swipe and turns off the App Exposé swipe.
    /// An unknown value turns the swipe off.
    init(trackpad: (String) -> Int?, dock: (String) -> Bool?) {
        func swipes(_ fingers: String) -> Swipes {
            Swipes(horizontal: HorizontalSwipe(rawValue: trackpad("Trackpad\(fingers)FingerHorizSwipeGesture") ?? 2) ?? .off,
                   vertical: VerticalSwipe(rawValue: trackpad("Trackpad\(fingers)FingerVertSwipeGesture") ?? 2) ?? .off)
        }
        self.init(threeFingers: swipes("Three"), fourFingers: swipes("Four"),
                  missionControlEnabled: dock("showMissionControlGestureEnabled") ?? true,
                  appExposeEnabled: dock("showAppExposeGestureEnabled") ?? false)
    }

    // macOS writes the trackpad settings to both domains, so the second one answers when the first one has no value.
    private static let trackpadDomains = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]

    /// Read for each swipe, so a change in System Settings applies to the next swipe.
    static func current() -> GestureSettings {
        GestureSettings(
            trackpad: { key in trackpadDomains.lazy.compactMap { CFPreferencesCopyAppValue(key as CFString, $0 as CFString) as? Int }.first },
            dock: { key in CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString) as? Bool })
    }
}
