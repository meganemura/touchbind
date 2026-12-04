// Collects every HID interface of each USB device with a digitizer, what the app read from the panel since launch,
// the gesture settings and the screens, for a report about another panel.
// It reads the registry, the gesture defaults and the screen list only. It never opens a device or reads a touch.
// The text is a pure function of the collected values, so a test can pin it without a panel.
import AppKit
import IOKit
import IOKit.hid

struct DiagnosticInfo {
    struct Usage: Equatable {
        let page: Int
        let usage: Int
    }

    /// The display that an event service carries. A display UUID identifies one monitor for years,
    /// so the info keeps only the screen it points to.
    enum EventServiceDisplay: Equatable {
        case notSet
        /// An index into the screens of the info.
        case screen(Int)
        case noScreen
    }

    struct Interface {
        var vendorID: Int?
        var productID: Int?
        var product: String?
        var manufacturer: String?
        var transport: String?
        var primaryUsage: Usage?
        var usagePairs: [Usage]
        var maxInputReportSize: Int?
        var maxFeatureReportSize: Int?
        var reportDescriptor: [UInt8]
        /// One value for each AppleUserHIDEventService of the interface.
        var eventServices: [EventServiceDisplay]

        /// The primary usage shows only the first top-level collection, so the usage pairs must also be checked.
        var isDigitizer: Bool {
            primaryUsage?.page == 0x0D || usagePairs.contains(Usage(page: 0x0D, usage: 0x04))
        }
    }

    /// A panel can also have a mouse interface, which tells how the panel behaves before it switches to multi-touch.
    struct USBDevice {
        var interfaces: [Interface]
    }

    struct Screen {
        var name: String
        var number: UInt32
        var frame: CGRect
        var rotation: Double

        var isPanel: Bool { Panel.isDisplay(named: name) }
    }

    var app: String
    var system: String
    var status: String
    var isBound: Bool
    var certification: CertificationRead
    var reports: ReportCounts
    var gesturesOn: Bool
    var gestures: GestureSettings
    var devices: [USBDevice]
    var screens: [Screen]

    private static let descriptorBytesPerLine = 32

    var text: String {
        var lines = [
            app, system, "Status: \(status)", "Binding in place: \(isBound ? "yes" : "no")",
            "Certification read: \(Self.text(for: certification))", "Reports since launch: \(Self.text(for: reports))",
            "Trackpad gestures: \(Self.text(for: gestures, on: gesturesOn))",
        ]
        if devices.isEmpty { lines += ["", "No USB digitizer"] }
        for (index, device) in devices.enumerated() {
            lines += ["", "USB device \(index + 1)"]
            for (index, interface) in device.interfaces.enumerated() {
                lines += ["  Interface \(index + 1)"] + Self.lines(for: interface).map { "    " + $0 }
            }
        }
        for (index, screen) in screens.enumerated() {
            lines += ["", "Screen \(index + 1)"] + Self.lines(for: screen).map { "  " + $0 }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func text(for certification: CertificationRead) -> String {
        switch certification {
        case .notTried: "not tried"
        case .succeeded(let length, let tries): "succeeded with length \(length) on try \(tries)"
        case .failed(let result, let tries): "failed with IOReturn \(String(format: "0x%08x", UInt32(bitPattern: result))) on try \(tries)"
        }
    }

    private static func text(for reports: ReportCounts) -> String {
        let received = reports.received
        return received.isEmpty ? "none" : received.map { "id \($0.id) × \($0.count)" }.joined(separator: ", ")
    }

    private static func text(for gestures: GestureSettings, on: Bool) -> String {
        func swipes(_ swipes: GestureSettings.Swipes) -> String { "horizontal \(swipes.horizontal), vertical \(swipes.vertical)" }
        return "\(on ? "on" : "off"); 3 fingers \(swipes(gestures.threeFingers)); 4 fingers \(swipes(gestures.fourFingers)); "
            + "Mission Control \(gestures.missionControlEnabled ? "on" : "off"); App Exposé \(gestures.appExposeEnabled ? "on" : "off")"
    }

    private static func lines(for interface: Interface) -> [String] {
        var lines = [
            "Vendor ID: \(hex(interface.vendorID, digits: 4))",
            "Product ID: \(hex(interface.productID, digits: 4))",
            "Product: \(interface.product ?? "unknown")",
            "Manufacturer: \(interface.manufacturer ?? "unknown")",
            "Transport: \(interface.transport ?? "unknown")",
            "Primary usage: \(interface.primaryUsage.map(usage) ?? "unknown")",
            "Usage pairs: \(interface.usagePairs.isEmpty ? "none" : interface.usagePairs.map(usage).joined(separator: " "))",
            "Max input report size: \(interface.maxInputReportSize.map(String.init) ?? "unknown")",
            "Max feature report size: \(interface.maxFeatureReportSize.map(String.init) ?? "unknown")",
        ]
        if interface.eventServices.isEmpty { lines.append("Event service: none") }
        for (index, display) in interface.eventServices.enumerated() {
            lines.append("Event service \(index + 1) displayUUID: \(text(for: display))")
        }
        lines.append("Report descriptor: \(interface.reportDescriptor.count) bytes")
        lines += descriptorLines(interface.reportDescriptor).map { "  " + $0 }
        return lines
    }

    private static func text(for display: EventServiceDisplay) -> String {
        switch display {
        case .notSet: "not set"
        case .screen(let index): "matches Screen \(index + 1)"
        case .noScreen: "does not match a screen"
        }
    }

    private static func lines(for screen: Screen) -> [String] {
        [
            "Name: \(screen.name)",
            "Number: \(screen.number)",
            "Frame: origin \(number(screen.frame.minX)), \(number(screen.frame.minY)) size \(number(screen.frame.width)) x \(number(screen.frame.height))",
            "Rotation: \(number(screen.rotation))",
            "Panel screen: \(screen.isPanel ? "yes" : "no")",
        ]
    }

    private static func descriptorLines(_ bytes: [UInt8]) -> [String] {
        stride(from: 0, to: bytes.count, by: descriptorBytesPerLine).map { start in
            bytes[start..<min(start + descriptorBytesPerLine, bytes.count)].map { String(format: "%02x", $0) }.joined(separator: " ")
        }
    }

    private static func hex(_ value: Int?, digits: Int) -> String {
        value.map { String(format: "0x%0\(digits)x", $0) } ?? "unknown"
    }

    private static func usage(_ usage: Usage) -> String { String(format: "0x%02x/0x%02x", usage.page, usage.usage) }

    private static func number(_ value: Double) -> String { String(format: "%g", value) }
}

extension DiagnosticInfo {
    static func collect(app name: String, status: String, isBound: Bool,
                        certification: CertificationRead, reports: ReportCounts, gesturesOn: Bool) -> DiagnosticInfo {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let screens = NSScreen.screens
        let screenUUIDs = screens.map { uuid(of: displayID(of: $0)) }
        return DiagnosticInfo(
            app: "\(name) \(version)", system: "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            status: status, isBound: isBound, certification: certification, reports: reports,
            gesturesOn: gesturesOn, gestures: .current(),
            devices: usbDevices(screenUUIDs: screenUUIDs).filter { $0.interfaces.contains(where: \.isDigitizer) },
            screens: screens.map { screen in
                let number = displayID(of: screen)
                return Screen(name: screen.localizedName, number: number, frame: screen.frame, rotation: CGDisplayRotation(number))
            })
    }

    private struct USBDeviceKey: Hashable {
        let vendorID: Int?
        let productID: Int?
        let locationID: Int?
    }

    /// The registry holds the HID properties without Input Monitoring, which a person who reports a panel may not have granted yet.
    /// The interfaces of one USB device share its location ID, and a second unit of the same model on another port has another one.
    private static func usbDevices(screenUUIDs: [String?]) -> [USBDevice] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOHIDDeviceKey), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var keys: [USBDeviceKey] = []
        var interfaces: [USBDeviceKey: [Interface]] = [:]
        for service in Binding.services(in: iterator) {
            defer { IOObjectRelease(service) }
            guard property(service, kIOHIDTransportKey) as String? == "USB" else { continue }
            let key = USBDeviceKey(vendorID: property(service, kIOHIDVendorIDKey), productID: property(service, kIOHIDProductIDKey),
                                   locationID: property(service, kIOHIDLocationIDKey))
            if interfaces[key] == nil { keys.append(key) }
            interfaces[key, default: []].append(interface(service, screenUUIDs: screenUUIDs))
        }
        // The registry lists the interfaces in no fixed order, so two reports from one panel would number them differently.
        return keys.map { key in
            USBDevice(interfaces: interfaces[key]!.sorted { order($0).lexicographicallyPrecedes(order($1)) })
        }
    }

    private static func order(_ interface: Interface) -> [Int] {
        [interface.isDigitizer ? 0 : 1, interface.primaryUsage?.page ?? .max, interface.primaryUsage?.usage ?? .max]
    }

    // The serial number is left out. It identifies one unit and its owner, and it does not tell how a panel works.
    private static func interface(_ service: io_service_t, screenUUIDs: [String?]) -> Interface {
        let page: Int? = property(service, kIOHIDPrimaryUsagePageKey)
        let usage: Int? = property(service, kIOHIDPrimaryUsageKey)
        let pairs: [[String: Int]] = property(service, kIOHIDDeviceUsagePairsKey) ?? []
        let descriptor: Data = property(service, kIOHIDReportDescriptorKey) ?? Data()
        return Interface(
            vendorID: property(service, kIOHIDVendorIDKey), productID: property(service, kIOHIDProductIDKey),
            product: property(service, kIOHIDProductKey), manufacturer: property(service, kIOHIDManufacturerKey),
            transport: property(service, kIOHIDTransportKey),
            primaryUsage: page.flatMap { page in usage.map { Usage(page: page, usage: $0) } },
            usagePairs: pairs.compactMap { pair in
                pair[kIOHIDDeviceUsagePageKey].flatMap { page in pair[kIOHIDDeviceUsageKey].map { Usage(page: page, usage: $0) } }
            },
            maxInputReportSize: property(service, kIOHIDMaxInputReportSizeKey),
            maxFeatureReportSize: property(service, kIOHIDMaxFeatureReportSizeKey),
            reportDescriptor: [UInt8](descriptor),
            eventServices: eventServiceDisplays(below: service).map { display in
                guard let display else { return .notSet }
                return screenUUIDs.firstIndex(of: display).map(EventServiceDisplay.screen) ?? .noScreen
            })
    }

    private static func eventServiceDisplays(below interface: io_service_t) -> [String?] {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(interface, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var displays: [String?] = []
        for service in Binding.services(in: iterator) {
            if IOObjectConformsTo(service, "AppleUserHIDEventService") != 0 { displays.append(Binding.boundDisplay(of: service)) }
            IOObjectRelease(service)
        }
        return displays
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    }

    private static func uuid(of display: CGDirectDisplayID) -> String? {
        CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
    }

    private static func property<Value>(_ service: io_service_t, _ key: String) -> Value? {
        IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Value
    }
}
