// Makes macOS take the panel as a native touchscreen, presses the Dock item under a tap, runs the trackpad swipes,
// and shows the state in the menu bar.
// It touches the panel only with both permissions. The product name comes from the bundle, so a rename is one edit in the build script.
import AppKit
import IOKit.hid
import ServiceManagement

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ProcessInfo.processInfo.processName
    private var lifecycle = Lifecycle()
    private let binding = Binding()
    private let digitizer = Digitizer()
    private var taps = TapDetector()
    private var swipes = SwipeDetector()
    private var live = LiveSwipe()
    private var touching = false
    private var liveFingerCounts = LiveSwipe.FingerCounts()
    private var naturalScrolling = true
    private static let followKey = "swipeFollowsFingers"
    private var followOn = UserDefaults.standard.object(forKey: followKey) as? Bool ?? true
    // On by default, because it is closer to the trackpad. While the panel is seized, apps never see the hand lift,
    // and Chrome can keep a touch until it restarts, so the menu can turn it off.
    private static let holdKey = "holdTouchesDuringSwipes"
    private var holdOn = UserDefaults.standard.object(forKey: holdKey) as? Bool ?? true
    private static let gesturesKey = "trackpadGestures"
    private var gesturesOn = UserDefaults.standard.object(forKey: gesturesKey) as? Bool ?? true
    /// Nil when no screen shows the panel, or when its display is rotated.
    private var mapping: PanelMapping?
    /// A busy Dock or a Space that is still moving can hold an Accessibility call or a posted event for a long time.
    /// The taps and the swipes run in order on their own queues, so the touch reports on the main thread never wait for them,
    /// and a swipe never waits for a slow tap.
    private let tapActions = DispatchQueue(label: "taps")
    private let swipeActions = DispatchQueue(label: "swipes")
    private var item: NSStatusItem!
    private var canListen = false
    private var canPress = false
    private lazy var about = AboutWindow(name: name)

    func applicationDidFinishLaunching(_: Notification) {
        log("launched")
        swipeActions.async { KeyboardShortcut.prepare() }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = NSMenu()
        item.menu?.delegate = self
        showPhase()
        binding.onBound = { [weak self] in self?.handle(.bound) }
        digitizer.onPresence = { [weak self] present in self?.handle(present ? .panelConnected : .panelDisconnected) }
        digitizer.onOpenFailed = { [weak self] code in self?.handle(.openFailed(code)) }
        digitizer.onReport = { [weak self] bytes in self?.receive(bytes) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) {
            [weak self] _ in self?.findPanelScreen()
        }
        findPanelScreen()
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        checkPermissions()
    }

    func applicationWillTerminate(_: Notification) { digitizer.stop() }

    /// Opening the app again shows the controls, because the menu bar can hide the icon behind the notch.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        if !canListen {
            openPrivacyPane("Privacy_ListenEvent")
        } else if !canPress {
            openPrivacyPane("Privacy_Accessibility")
        } else {
            item.button?.performClick(nil)
        }
        return true
    }

    private func handle(_ event: Lifecycle.Event) {
        let before = lifecycle.phase
        for effect in lifecycle.handle(event) {
            switch effect {
            case .watchPanel: digitizer.watch()
            case .stopListening:
                digitizer.stop()
                taps.cancel()
                swipes.cancel()
                // A Space must not stay halfway when the panel goes away in the middle of a swipe.
                if let swipe = live.live {
                    DockSwipe.post(DockSwipe.event(for: .cancelled(swipe.axis, direction: swipe.direction), naturalScrolling: naturalScrolling))
                }
                live.cancel()
            case .bind(let display): binding.bind(to: display)
            case .unbind: binding.unbind()
            case .listen: digitizer.listen()
            }
        }
        if lifecycle.phase != before {
            log(status)
            showPhase()
        }
    }

    private func checkPermissions() {
        canListen = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        canPress = AXIsProcessTrusted()
        handle(.permissions(granted: canListen && canPress))
        if !(canListen && canPress) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.checkPermissions() }
        }
    }

    /// The display of the panel gives the binding its UUID and the taps their place. Both change only with the screens,
    /// and the lookup walks every screen, so it runs once per change and not once per report.
    private func findPanelScreen() {
        let screen = NSScreen.screens.first { Panel.isDisplay(named: $0.localizedName) }
        let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        let uuid = number.flatMap { CGDisplayCreateUUIDFromDisplayID($0)?.takeRetainedValue() }
        mapping = number.flatMap { CGDisplayRotation($0) == 0 ? PanelMapping(displayBounds: CGDisplayBounds($0)) : nil }
        handle(.display(uuid.map { CFUUIDCreateString(nil, $0) as String }))
    }

    private func receive(_ bytes: UnsafeBufferPointer<UInt8>) {
        guard let contacts = PanelReport.contacts(in: bytes), let mapping else { return }
        let fingers = mapping.fingers(for: contacts)
        if let tap = taps.update(fingers) { tapActions.async { SystemItem.press(at: tap) } }
        let now = ProcessInfo.processInfo.systemUptime
        if !fingers.isEmpty, !touching { startSequence() }
        touching = !fingers.isEmpty
        follow(live.update(fingers, at: now, size: mapping.displayBounds.size, fingerCounts: liveFingerCounts))
        // With Hold Touches During Swipes on, macOS gets no touches while a swipe follows the hand, so no app scrolls under it.
        // The panel goes back at the first report with no finger, so the next touch reaches macOS.
        digitizer.seize(holdOn && !fingers.isEmpty && live.live != nil)
        if let swipe = swipes.update(fingers, at: now) { run(swipe) }
        if fingers.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + SwipeDetector.gap) { [weak self] in
                guard let self else { return }
                let time = ProcessInfo.processInfo.systemUptime
                follow(live.end(at: time, size: self.mapping?.displayBounds.size ?? CGSize(width: 1, height: 1)))
                if let swipe = swipes.end(at: time) { run(swipe) }
            }
        }
    }

    /// The settings are read once for each touch sequence, so a change in System Settings applies to the next one.
    private func startSequence() {
        let settings = GestureSettings.current()
        liveFingerCounts = gesturesOn && followOn && DockSwipe.isAvailable ? settings.liveFingerCounts : LiveSwipe.FingerCounts()
        naturalScrolling = CFPreferencesCopyAppValue("com.apple.swipescrolldirection" as CFString, kCFPreferencesAnyApplication) as? Bool ?? true
    }

    private func follow(_ outputs: [LiveSwipe.Output]) {
        guard !outputs.isEmpty else { return }
        let panel = mapping?.displayBounds
        let natural = naturalScrolling
        swipeActions.async {
            for output in outputs {
                if case .began = output { Self.movePointer(onto: panel) }
                DockSwipe.post(DockSwipe.event(for: output, naturalScrolling: natural))
                if case .changed = output { continue }
                log("follow: \(output)")
            }
        }
    }

    private func run(_ swipe: Swipe) {
        guard gesturesOn else { return }
        // A live swipe already moved the Space or Mission Control.
        let count = swipe.fingers == .three ? 3 : 4
        let counts = switch swipe.direction {
        case .left, .right: liveFingerCounts.horizontal
        case .up: liveFingerCounts.up
        case .down: liveFingerCounts.down
        }
        if counts.contains(count) { return }
        let panel = mapping?.displayBounds
        swipeActions.async { Self.perform(swipe, on: panel) }
    }

    /// A touch does not move the pointer, and macOS moves the Spaces of the display under the pointer,
    /// so the pointer goes to the middle of the panel first when it is on another display.
    private static func movePointer(onto panel: CGRect?) {
        guard let panel, let pointer = CGEvent(source: nil)?.location, !panel.contains(pointer) else { return }
        // The posted move reaches the Dock later than the swipe, so the warp moves the pointer at once.
        CGWarpMouseCursorPosition(CGPoint(x: panel.midX, y: panel.midY))
        CGEvent(mouseEventSource: KeyboardShortcut.source, mouseType: .mouseMoved,
                mouseCursorPosition: CGPoint(x: panel.midX, y: panel.midY), mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    /// The settings and the shortcuts are read for each swipe, so a change in System Settings needs no restart.
    private static func perform(_ swipe: Swipe, on panel: CGRect?) {
        guard let action = GestureSettings.current().action(for: swipe) else { return }
        guard let shortcut = KeyboardShortcut.current(for: action) else { return log("gesture \(action): the keyboard shortcut is off") }
        movePointer(onto: panel)
        shortcut.post()
        log("gesture: \(action)")
    }

    private var status: String {
        switch lifecycle.phase {
        case .waitingForPermission: "Waiting for permission"
        case .noPanel: "Panel not connected"
        case .noDisplay: "Panel display not found"
        case .connecting: "Connecting native touch"
        case .active: "Active: native touch"
        case .failed(let code): "Cannot open the panel: " + String(format: "0x%08x", UInt32(bitPattern: code))
        }
    }

    /// Each phase has its own shape as well as its own color, so the state is clear without color.
    private var statusImage: NSImage? {
        // A filled symbol has two layers, and its mark must stay white to show on the colored shape.
        let (symbol, colors): (String, [NSColor]) = switch lifecycle.phase {
        case .waitingForPermission: ("lock.fill", [.systemOrange])
        case .noPanel: ("cable.connector.slash", [.secondaryLabelColor])
        case .noDisplay: ("display.trianglebadge.exclamationmark", [.systemYellow])
        case .connecting: ("arrow.triangle.2.circlepath", [.systemOrange])
        case .active: ("checkmark.circle.fill", [.white, .systemGreen])
        case .failed: ("xmark.octagon.fill", [.white, .systemRed])
        }
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: colors))
    }

    private func statusView() -> NSView {
        // A fixed width keeps the text of every state at the same place.
        let icon = NSImageView(image: statusImage ?? NSImage())
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let label = NSTextField(labelWithString: status)
        label.font = .menuFont(ofSize: 0)
        label.textColor = .secondaryLabelColor
        let row = NSStackView(views: [icon, label])
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 3, left: 14, bottom: 3, right: 14)
        row.frame.size = row.fittingSize
        return row
    }

    /// A dimmed icon is hard to find in a full menu bar, so the state changes the shape and keeps full strength.
    private func showPhase() {
        let isOn = lifecycle.phase == .active || lifecycle.phase == .connecting
        // The hand leaves its upper right empty, so at the default size it looks smaller and farther from its neighbors.
        // At 15 points the image is 20 points high, and the menu bar of the other display cuts its top and bottom.
        item.button?.image = NSImage(systemSymbolName: isOn ? "hand.tap.fill" : "hand.tap", accessibilityDescription: "\(name): \(status)")?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        item.button?.toolTip = "\(name): \(status)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // A disabled item would dim the colored icon, so the status is a view that the menu cannot select.
        let statusItem = NSMenuItem()
        statusItem.view = statusView()
        menu.addItem(statusItem)
        if !canListen || !canPress {
            menu.addItem(.separator())
            if !canListen { menu.addItem(withTitle: "Allow Input Monitoring…", action: #selector(openInputMonitoring), keyEquivalent: "").target = self }
            if !canPress { menu.addItem(withTitle: "Allow Accessibility…", action: #selector(openAccessibility), keyEquivalent: "").target = self }
        }
        menu.addItem(.separator())
        let launchAtLogin = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLogin.target = self
        launchAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let gestures = menu.addItem(withTitle: "Trackpad Gestures", action: #selector(toggleGestures), keyEquivalent: "")
        gestures.target = self
        gestures.state = gesturesOn ? .on : .off
        if DockSwipe.isAvailable {
            let follow = menu.addItem(withTitle: "Swipe Follows Fingers", action: gesturesOn ? #selector(toggleFollow) : nil, keyEquivalent: "")
            follow.target = self
            follow.state = followOn ? .on : .off
            let hold = menu.addItem(withTitle: "Hold Touches During Swipes", action: gesturesOn && followOn ? #selector(toggleHold) : nil, keyEquivalent: "")
            hold.target = self
            hold.state = holdOn ? .on : .off
        }
        menu.addItem(withTitle: "About \(name)", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func openInputMonitoring() { openPrivacyPane("Privacy_ListenEvent") }
    @objc private func openAccessibility() { openPrivacyPane("Privacy_Accessibility") }

    @objc private func toggleGestures() {
        gesturesOn.toggle()
        UserDefaults.standard.set(gesturesOn, forKey: Self.gesturesKey)
        log("trackpad gestures: \(gesturesOn ? "on" : "off")")
    }

    @objc private func toggleFollow() {
        followOn.toggle()
        UserDefaults.standard.set(followOn, forKey: Self.followKey)
        log("swipe follows fingers: \(followOn ? "on" : "off")")
    }

    @objc private func toggleHold() {
        holdOn.toggle()
        UserDefaults.standard.set(holdOn, forKey: Self.holdKey)
        log("hold touches during swipes: \(holdOn ? "on" : "off")")
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
            log("launch at login: \(service.status == .enabled ? "on" : "off")")
        } catch {
            log("launch at login failed: \(error.localizedDescription)")
        }
        // macOS can hold a new login item until the person approves it in System Settings.
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    private func openPrivacyPane(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    /// The diagnostic info is collected each time, so it shows the panel and the screens as they are now.
    @objc private func showAbout() {
        let info = DiagnosticInfo.collect(app: name, status: status, isBound: lifecycle.bound,
                                          certification: digitizer.certification, reports: digitizer.reports, gesturesOn: gesturesOn)
        about.show(diagnostics: info.text)
    }
}

let application = NSApplication.shared
let app = App()
application.delegate = app
application.setActivationPolicy(.accessory)
application.run()
