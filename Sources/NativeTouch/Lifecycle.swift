// The lifecycle of native touch as one value: what the app knows, and the work that a change asks for.
// It has no IOKit or AppKit calls, so the tests can pin the order of the work. The app runs the effects.

struct Lifecycle {
    enum Event: Equatable {
        case permissions(granted: Bool)
        case panelConnected
        case panelDisconnected
        /// The display of the panel, or nil when no screen shows it.
        case display(String?)
        /// macOS attached the digitizer with the display, so the panel can switch to multi-touch.
        case bound
        case openFailed(Int32)
    }

    enum Effect: Equatable {
        case watchPanel
        /// Stops reading reports and forgets an open tap or swipe.
        case stopListening
        case bind(display: String)
        case unbind
        /// Opens the digitizer without seizing it and switches the panel to multi-touch.
        case listen
    }

    enum Phase: Equatable {
        case waitingForPermission
        case noPanel
        case noDisplay
        case connecting
        case active
        case failed(Int32)
    }

    private enum Target: Equatable {
        case idle
        case noDisplay
        case native(display: String)
    }

    private var permitted = false
    private var panelConnected = false
    private var display: String?
    private(set) var bound = false
    private var failure: Int32?

    private var target: Target {
        guard permitted, panelConnected else { return .idle }
        return display.map { .native(display: $0) } ?? .noDisplay
    }

    var phase: Phase {
        if !permitted { return .waitingForPermission }
        if !panelConnected { return .noPanel }
        if display == nil { return .noDisplay }
        if let failure { return .failed(failure) }
        return bound ? .active : .connecting
    }

    mutating func handle(_ event: Event) -> [Effect] {
        let before = target
        var effects: [Effect] = []
        switch event {
        case .permissions(let granted):
            if granted, !permitted { effects.append(.watchPanel) }
            permitted = granted
        case .panelConnected: panelConnected = true
        case .panelDisconnected: panelConnected = false
        case .display(let uuid): display = uuid
        case .bound:
            guard case .native = before, !bound else { return [] }
            bound = true
            return [.listen]
        case .openFailed(let code):
            failure = code
            return [.stopListening]
        }
        let after = target
        guard after != before else { return effects }
        bound = false
        failure = nil
        effects.append(.stopListening)
        switch after {
        // A replugged panel gets the display from the binding as it attaches, so a disconnect keeps the binding.
        case .idle: break
        case .noDisplay: effects.append(.unbind)
        case .native(let display): effects.append(.bind(display: display))
        }
        return effects
    }
}
