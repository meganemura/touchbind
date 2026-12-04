// Collects the facts that a report about another panel needs: the USB digitizers, their displayUUID and the screens.
// It reads the registry and the screen list only. It never opens a device or reads a touch.
// The text is a pure function of the collected values, so a test can pin it without a panel.
import AppKit
import IOKit
import IOKit.hid

struct DiagnosticInfo {
    struct Usage: Equatable {
        let page: Int
        let usage: Int
    }

    struct Device {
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
        /// One value for each AppleUserHIDEventService of the device, nil when the service has no displayUUID.
        var eventServiceDisplays: [String?]

        /// The primary usage shows only the first top-level collection, so the usage pairs must also be checked.
        var isDigitizer: Bool {
            primaryUsage?.page == 0x0D || usagePairs.contains(Usage(page: 0x0D, usage: 0x04))
        }
    }

    struct Screen {
        var name: String
        var number: UInt32
        var frame: CGRect
        var rotation: Double
        var uuid: String?
    }

    var app: String
    var system: String
    var status: String
    var isBound: Bool
    var devices: [Device]
    var screens: [Screen]

    private static let descriptorBytesPerLine = 32

    var text: String {
        var lines = [app, system, "Status: \(status)", "Binding in place: \(isBound ? "yes" : "no")"]
        if devices.isEmpty { lines += ["", "No USB digitizer"] }
        for (index, device) in devices.enumerated() {
            lines += ["", "Digitizer \(index + 1)"] + Self.lines(for: device).map { "  " + $0 }
        }
        for (index, screen) in screens.enumerated() {
            lines += ["", "Screen \(index + 1)"] + Self.lines(for: screen).map { "  " + $0 }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func lines(for device: Device) -> [String] {
        var lines = [
            "Vendor ID: \(hex(device.vendorID, digits: 4))",
            "Product ID: \(hex(device.productID, digits: 4))",
            "Product: \(device.product ?? "unknown")",
            "Manufacturer: \(device.manufacturer ?? "unknown")",
            "Transport: \(device.transport ?? "unknown")",
            "Primary usage: \(device.primaryUsage.map(usage) ?? "unknown")",
            "Usage pairs: \(device.usagePairs.isEmpty ? "none" : device.usagePairs.map(usage).joined(separator: " "))",
            "Max input report size: \(device.maxInputReportSize.map(String.init) ?? "unknown")",
            "Max feature report size: \(device.maxFeatureReportSize.map(String.init) ?? "unknown")",
        ]
        if device.eventServiceDisplays.isEmpty { lines.append("Event service: none") }
        for (index, display) in device.eventServiceDisplays.enumerated() {
            lines.append("Event service \(index + 1) displayUUID: \(display ?? "not set")")
        }
        lines.append("Report descriptor: \(device.reportDescriptor.count) bytes")
        lines += descriptorLines(device.reportDescriptor).map { "  " + $0 }
        return lines
    }

    private static func lines(for screen: Screen) -> [String] {
        [
            "Name: \(screen.name)",
            "Number: \(screen.number)",
            "Frame: origin \(number(screen.frame.minX)), \(number(screen.frame.minY)) size \(number(screen.frame.width)) x \(number(screen.frame.height))",
            "Rotation: \(number(screen.rotation))",
            "UUID: \(screen.uuid ?? "unknown")",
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
    static func collect(app name: String, status: String, isBound: Bool) -> DiagnosticInfo {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        return DiagnosticInfo(
            app: "\(name) \(version)", system: "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            status: status, isBound: isBound, devices: usbDevices().filter(\.isDigitizer), screens: screens())
    }

    /// The registry holds the HID properties without Input Monitoring, which a person who reports a panel may not have granted yet.
    private static func usbDevices() -> [Device] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOHIDDeviceKey), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        return Binding.services(in: iterator).compactMap { service in
            defer { IOObjectRelease(service) }
            guard property(service, kIOHIDTransportKey) as String? == "USB" else { return nil }
            return device(service)
        }
    }

    // The serial number is left out. It identifies one unit and its owner, and it does not tell how a panel works.
    private static func device(_ service: io_service_t) -> Device {
        let page: Int? = property(service, kIOHIDPrimaryUsagePageKey)
        let usage: Int? = property(service, kIOHIDPrimaryUsageKey)
        let pairs: [[String: Int]] = property(service, kIOHIDDeviceUsagePairsKey) ?? []
        let descriptor: Data = property(service, kIOHIDReportDescriptorKey) ?? Data()
        return Device(
            vendorID: property(service, kIOHIDVendorIDKey), productID: property(service, kIOHIDProductIDKey),
            product: property(service, kIOHIDProductKey), manufacturer: property(service, kIOHIDManufacturerKey),
            transport: property(service, kIOHIDTransportKey),
            primaryUsage: page.flatMap { page in usage.map { Usage(page: page, usage: $0) } },
            usagePairs: pairs.compactMap { pair in
                pair[kIOHIDDeviceUsagePageKey].flatMap { page in pair[kIOHIDDeviceUsageKey].map { Usage(page: page, usage: $0) } }
            },
            maxInputReportSize: property(service, kIOHIDMaxInputReportSizeKey),
            maxFeatureReportSize: property(service, kIOHIDMaxFeatureReportSizeKey),
            reportDescriptor: [UInt8](descriptor), eventServiceDisplays: eventServiceDisplays(below: service))
    }

    private static func eventServiceDisplays(below device: io_service_t) -> [String?] {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(device, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var displays: [String?] = []
        for service in Binding.services(in: iterator) {
            if IOObjectConformsTo(service, "AppleUserHIDEventService") != 0 { displays.append(Binding.boundDisplay(of: service)) }
            IOObjectRelease(service)
        }
        return displays
    }

    private static func screens() -> [Screen] {
        NSScreen.screens.map { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
            let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
            return Screen(name: screen.localizedName, number: number, frame: screen.frame, rotation: CGDisplayRotation(number),
                          uuid: uuid.map { CFUUIDCreateString(nil, $0) as String })
        }
    }

    private static func property<Value>(_ service: io_service_t, _ key: String) -> Value? {
        IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Value
    }
}
