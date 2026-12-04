// Presses the Dock item or the Mission Control window under a tap, through the Accessibility API.
// The Dock and WindowManager drop every contact that macOS does not mark as a finger. macOS marks a finger only
// when the panel reports TouchValid, which this panel does not, so a native tap on them does nothing by itself.
import AppKit
import ApplicationServices

enum SystemItem {
    /// The Dock is asked first, because most taps that need help are on the Dock.
    /// WindowManager shows Mission Control, and it has an element under a tap only while Mission Control is open.
    static func press(at point: CGPoint) {
        if let item = element(at: point, in: "com.apple.dock"), role(of: item) == kAXDockItemRole {
            log("Dock press: \(AXUIElementPerformAction(item, kAXPressAction as CFString).rawValue)")
        } else if let window = element(at: point, in: "com.apple.WindowManager"), actions(of: window).contains(kAXPressAction) {
            log("Mission Control press: \(AXUIElementPerformAction(window, kAXPressAction as CFString).rawValue)")
        }
    }

    private static func element(at point: CGPoint, in bundleID: String) -> AXUIElement? {
        guard let process = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return nil }
        let application = AXUIElementCreateApplication(process.processIdentifier)
        // A busy process must not hold the next taps for long.
        AXUIElementSetMessagingTimeout(application, 0.3)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(application, Float(point.x), Float(point.y), &element) == .success else { return nil }
        return element
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func actions(of element: AXUIElement) -> [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success else { return [] }
        return names as? [String] ?? []
    }
}
