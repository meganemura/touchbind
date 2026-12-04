// Makes macOS take the real panel as the touchscreen of its display. It does not read touch input.
// macOS reads the undocumented displayUUID of a digitizer once, when the digitizer attaches.
// A user process can write that value into the service properties, so the value must arrive before the attach.
import Foundation
import IOKit
import IOUSBHost

final class Binding {
    /// The digitizer of the panel now carries the display, so the panel can send multi-touch reports. Runs on the main thread.
    var onBound: () -> Void = {}

    // When the writes waited for a busy main thread, macOS attached the digitizer first.
    private let queue = DispatchQueue(label: "touchscreen binding", qos: .userInteractive)
    /// Read and written only on the queue.
    private var displayUUID: String?
    private let port = IONotificationPortCreate(kIOMainPortDefault)
    private var arrivals: io_iterator_t = 0

    init() {
        IONotificationPortSetDispatchQueue(port, queue)
        queue.sync {
            IOServiceAddMatchingNotification(
                port, kIOFirstMatchNotification, IOServiceMatching("AppleUserHIDEventService"),
                { context, iterator in
                    Unmanaged<Binding>.fromOpaque(context!).takeUnretainedValue().servicesAppeared(iterator)
                }, Unmanaged.passUnretained(self).toOpaque(), &arrivals)
            // The notification fires only after its iterator is drained once.
            Self.services(in: arrivals).forEach { IOObjectRelease($0) }
        }
    }

    /// A panel can carry the value and still be unknown to macOS, when the value came after the attach.
    /// Nothing tells these apart, so a new binding always makes macOS attach the panel again.
    func bind(to displayUUID: String) {
        queue.async { [self] in
            let wasBound = self.displayUUID == displayUUID
            self.displayUUID = displayUUID
            let digitizers = Self.panelDigitizers()
            defer { digitizers.forEach { IOObjectRelease($0) } }
            if wasBound {
                // A service without the value is one that servicesAppeared has not handled yet.
                if !digitizers.isEmpty, digitizers.allSatisfy({ Self.boundDisplay(of: $0) == displayUUID }) { bound() }
                return
            }
            digitizers.forEach(write)
            // When the digitizer service is missing, the reset makes macOS create it again.
            // The reset blocks for about 60 ms, and the queue must stay free for the new service.
            DispatchQueue.global(qos: .userInitiated).async { Self.reconnectPanel() }
        }
    }

    func unbind() { queue.async { self.displayUUID = nil } }

    private func servicesAppeared(_ iterator: io_iterator_t) {
        for service in Self.services(in: iterator) {
            defer { IOObjectRelease(service) }
            guard displayUUID != nil, Self.isPanelDigitizer(service) else { continue }
            write(to: service)
            bound()
        }
    }

    private func bound() { DispatchQueue.main.async { self.onBound() } }

    private func write(to digitizer: io_service_t) {
        guard let displayUUID else { return }
        let result = IORegistryEntrySetCFProperty(digitizer, "displayUUID" as CFString, displayUUID as CFString)
        log("bind digitizer to \(displayUUID): \(String(format: "0x%08x", result))")
    }

    /// macOS attaches the digitizer again after the reset, and servicesAppeared writes the display first.
    private static func reconnectPanel() {
        let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
        matching["idVendor"] = Panel.vendorID
        matching["idProduct"] = Panel.productID
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return log("reconnect: no USB device") }
        do {
            let device = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
            defer { device.destroy() }
            try device.reset()
            log("reconnect: USB reset")
        } catch {
            log("reconnect failed: \(error)")
        }
    }

    private static func panelDigitizers() -> [io_service_t] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleUserHIDEventService"), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        return services(in: iterator).filter { service in
            if isPanelDigitizer(service) { return true }
            IOObjectRelease(service)
            return false
        }
    }

    private static func services(in iterator: io_iterator_t) -> [io_service_t] {
        Array(sequence(state: iterator) { iterator in
            let service = IOIteratorNext(iterator)
            return service == 0 ? nil : service
        })
    }

    private static func isPanelDigitizer(_ service: io_service_t) -> Bool {
        number(service, "VendorID") == Panel.vendorID && number(service, "PrimaryUsagePage") == 0x0D && number(service, "PrimaryUsage") == 0x04
    }

    /// The written value lives in the service properties, not in the registry entry itself.
    private static func boundDisplay(of service: io_service_t) -> String? {
        let properties = IORegistryEntryCreateCFProperty(service, "HIDEventServiceProperties" as CFString, nil, 0)?.takeRetainedValue()
        return (properties as? [String: Any])?["displayUUID"] as? String
    }

    private static func number(_ service: io_service_t, _ key: String) -> Int? {
        IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Int
    }
}
