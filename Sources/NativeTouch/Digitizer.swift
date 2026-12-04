// The digitizer interface of the panel. The app only listens: macOS reads the touches itself,
// and the app needs the reports only to find taps for the Dock. It never seizes the device.
import Foundation
import IOKit.hid

final class Digitizer {
    var onPresence: (Bool) -> Void = { _ in }
    /// The bytes are valid only during the call.
    var onReport: (UnsafeBufferPointer<UInt8>) -> Void = { _ in }
    var onOpenFailed: (IOReturn) -> Void = { _ in }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var device: IOHIDDevice?
    private var isOpen = false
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
        IOHIDDeviceRegisterInputReportCallback(device, buffer, Self.bufferSize, { context, _, _, _, _, bytes, length in
            Unmanaged<Digitizer>.fromOpaque(context!).takeUnretainedValue().onReport(UnsafeBufferPointer(start: bytes, count: length))
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        readCertification(of: device)
    }

    func stop() {
        guard let device, isOpen else { return }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        isOpen = false
    }

    // The panel sends only mouse reports until the host reads this report. The first read can time out
    // while the controller settles, and a blocked main thread would delay the Dock taps.
    private func readCertification(of device: IOHIDDevice) {
        DispatchQueue.global().async {
            for attempt in 1...3 {
                var report = [UInt8](repeating: 0, count: Panel.certificationLength)
                var length = CFIndex(report.count)
                let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, Panel.certificationReport, &report, &length)
                log("certification read \(attempt): \(String(format: "0x%08x", UInt32(bitPattern: result))) length \(length)")
                if result == kIOReturnSuccess { return }
                Thread.sleep(forTimeInterval: 0.25)
            }
        }
    }
}
