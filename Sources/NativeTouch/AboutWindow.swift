// The About window: the name and version of the app, and the diagnostic info for a person who reports another panel.
// It shows the text before the copy, so the person can read what they share. It does not collect the text itself.
import AppKit

final class AboutWindow: NSObject {
    private let name: String
    private var window: NSWindow?
    private let text = NSTextView()
    private let copyButton = NSButton(title: "Copy", target: nil, action: nil)

    init(name: String) { self.name = name }

    /// An accessory app stays behind other windows unless it comes to the front first.
    func show(diagnostics: String) {
        let window = self.window ?? makeWindow()
        self.window = window
        text.string = diagnostics
        copyButton.title = "Copy"
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text.string, forType: .string)
        copyButton.title = "Copied"
        log("copied diagnostic info")
    }

    private func makeWindow() -> NSWindow {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.widthAnchor.constraint(equalToConstant: 64).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 64).isActive = true
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let title = NSTextField(labelWithString: "\(name) \(version)")
        title.font = .boldSystemFont(ofSize: 15)
        let credits = NSTextField(labelWithString: "Touch on Mac for a USB touch panel.")
        credits.textColor = .secondaryLabelColor
        let heading = NSTextField(labelWithString: "Diagnostic info. Paste it into an issue to report another panel.")
        heading.font = .systemFont(ofSize: 11)
        heading.textColor = .secondaryLabelColor

        text.isEditable = false
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.textContainerInset = NSSize(width: 6, height: 6)
        let scroll = NSScrollView()
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        text.autoresizingMask = [.width]
        text.isVerticallyResizable = true
        text.textContainer?.widthTracksTextView = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 240).isActive = true

        copyButton.target = self
        copyButton.action = #selector(copyText)
        copyButton.bezelStyle = .push

        let stack = NSStackView(views: [icon, title, credits, heading, scroll, copyButton])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.setCustomSpacing(16, after: credits)
        scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 520),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "About \(name)"
        window.isReleasedWhenClosed = false
        window.contentView = stack
        window.center()
        return window
    }
}
