// The digitizer interface of the panel. The app listens: macOS reads the touches itself,
// and the app needs the reports to find taps and swipes. It seizes the device only while a swipe follows the hand.
// For the diagnostic info it keeps how the panel answered since launch, but never a finger position.
import Foundation
import IOKit.hid

enum CertificationRead: Equatable {
    case notTried
    case succeeded(length: Int, tries: Int)
    case failed(IOReturn, tries: Int)
}

/// The number of input reports for each report ID. A report without an ID counts as ID 0.
struct ReportCounts {
    // The panel can send a report for each frame of a touch, so a count is one array write.
    private var counts = [Int](repeating: 0, count: 256)

    mutating func count(_ id: UInt8) { counts[Int(id)] += 1 }

    /// The IDs with at least one report, in ascending order.
    var received: [(id: Int, count: Int)] {
        counts.indices.filter { counts[$0] > 0 }.map { (id: $0, count: counts[$0]) }
    }
}

final class Digitizer {
    var onPresence: (Bool) -> Void = { _ in }
    /// The bytes are valid only during the call.
    var onReport: (UnsafeBufferPointer<UInt8>) -> Void = { _ in }
    var onOpenFailed: (IOReturn) -> Void = { _ in }
    /// The latest read. Changes only on the main thread.
    private(set) var certification = CertificationRead.notTried
    /// Since launch, over every open of the device. Changes only on the main thread.
    private(set) var reports = ReportCounts()

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var device: IOHIDDevice?
    private var isOpen = false
    private var isSeized = false
    // IOKit can still hold the buffer when the device closes, so the buffer is never freed.
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
    private static let bufferSize = 512

    func watch() {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: Panel.vendorID, kIOHIDProductIDKey: Panel.productID, kIOHIDTransportKey: "USB",
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            // The primary usage keys see only the first top-level collection, which is not always the touch screen.
            // This call checks every usage pair of the interface.
            guard IOHIDDeviceConformsTo(device, UInt32(kHIDPage_Digitizer), UInt32(kHIDUsage_Dig_TouchScreen)) else { return }
            let digitizer = Unmanaged<Digitizer>.fromOpaque(context!).takeUnretainedValue()
            digitizer.device = device
            digitizer.onPresence(true)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            let digitizer = Unmanaged<Digitizer>.fromOpaque(context!).takeUnretainedValue()
            guard device == digitizer.device else { return }
            digitizer.stop()
            digitizer.device = nil
            digitizer.onPresence(false)
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    func listen() {
        guard let device, !isOpen else { return }
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else { return onOpenFailed(result) }
        isOpen = true
        IOHIDDeviceRegisterInputReportCallback(device, buffer, Self.bufferSize, { context, _, _, _, id, bytes, length in
            let digitizer = Unmanaged<Digitizer>.fromOpaque(context!).takeUnretainedValue()
            digitizer.reports.count(UInt8(truncatingIfNeeded: id))
            digitizer.onReport(UnsafeBufferPointer(start: bytes, count: length))
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        readCertification(of: device)
    }

    /// While seized, macOS gets no touches from the panel, so no app scrolls under a swipe. Only this app reads them.
    func seize(_ on: Bool) {
        guard let device, isOpen, on != isSeized else { return }
        IOHIDDeviceClose(device, IOOptionBits(isSeized ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
        let result = IOHIDDeviceOpen(device, IOOptionBits(on ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            log("seize \(on): \(String(format: "0x%08x", UInt32(bitPattern: result)))")
            if on { IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) }
            return
        }
        isSeized = on
    }

    func stop() {
        guard let device, isOpen else { return }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(isSeized ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
        isSeized = false
        isOpen = false
    }

    // The panel sends only mouse reports until the host reads this report. The first read can time out
    // while the controller settles, and a blocked main thread would delay the Dock taps.
    private func readCertification(of device: IOHIDDevice) {
        DispatchQueue.global().async {
            var read = CertificationRead.notTried
            for attempt in 1...3 {
                var report = [UInt8](repeating: 0, count: Panel.certificationLength)
                var length = CFIndex(report.count)
                let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, Panel.certificationReport, &report, &length)
                log("certification read \(attempt): \(String(format: "0x%08x", UInt32(bitPattern: result))) length \(length)")
                if result == kIOReturnSuccess {
                    read = .succeeded(length: length, tries: attempt)
                    break
                }
                read = .failed(result, tries: attempt)
                Thread.sleep(forTimeInterval: 0.25)
            }
            DispatchQueue.main.async { self.certification = read }
        }
    }
}
