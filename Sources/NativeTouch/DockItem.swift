// Presses the Dock item under a tap, through the Accessibility API.
// The Dock drops every contact that macOS does not mark as a finger. macOS marks a finger only when the panel
// reports TouchValid, which this panel does not, so a native tap on the Dock does nothing by itself.
import AppKit
import ApplicationServices

enum DockItem {
    static func press(at point: CGPoint) {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        let application = AXUIElementCreateApplication(dock.processIdentifier)
        // A busy Dock must not stall the touch input on the main thread.
        AXUIElementSetMessagingTimeout(application, 0.3)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(application, Float(point.x), Float(point.y), &element) == .success,
            let element, role(of: element) == kAXDockItemRole
        else { return }
        let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
        log("Dock press: \(result.rawValue)")
    }

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
