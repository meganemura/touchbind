// Posts the dock swipe gesture events that a trackpad gives for a swipe between Spaces, so a Space follows the hand.
// macOS has no public API for this. Since macOS 27 the Dock reads the gesture from an IOHID event inside the
// CGEvent, so the event carries both. The layout comes from public notes on the format, not from Apple.
// It only posts. `LiveSwipe` decides when and with which progress.
import CoreGraphics
import Foundation

enum DockSwipe {
    enum Phase: UInt8, Equatable {
        case began = 1, changed = 2, ended = 4, cancelled = 8
    }

    struct Event: Equatable {
        let motion: LiveSwipe.Axis
        let phase: Phase
        /// Signed, in the units of the Dock. See `LiveSwipe` for the scale. The velocity is along the motion.
        let progress: Double
        let velocity: Double
    }

    // The type field of a CGEvent, the dock control event type, and the HID event type of a dock swipe.
    private static let typeField = CGEventField(rawValue: 55)!
    private static let dockControl: Int64 = 30
    private static let hidTypeField = CGEventField(rawValue: 110)!
    private static let fluidTouchGesture: Int64 = 23
    private static let motionField = CGEventField(rawValue: 123)!
    private static let progressField = CGEventField(rawValue: 124)!
    private static let velocityXField = CGEventField(rawValue: 129)!
    private static let velocityYField = CGEventField(rawValue: 130)!
    private static let phaseField = CGEventField(rawValue: 132)!
    private static func motion(_ axis: LiveSwipe.Axis) -> UInt16 { axis == .horizontal ? 1 : 2 }
    private static let dockPrimaryFlavor: UInt16 = 3

    /// The IOHID queue element: a 28-byte header, the gesture, and a velocity child when it has a velocity or ends.
    /// All values are little-endian, and the fractions are 16.16 fixed point.
    static func bytes(for event: Event, timestamp: UInt64) -> [UInt8] {
        let hasVelocity = event.velocity != 0 || event.phase == .ended
        var bytes: [UInt8] = []
        append(timestamp, to: &bytes)
        append(UInt64(0), to: &bytes) // sender
        append(UInt32(0), to: &bytes) // options
        append(UInt32(0), to: &bytes) // attribute length
        append(UInt32(hasVelocity ? 2 : 1), to: &bytes)
        // The gesture: size, type, phase in the top byte of the options, depth and padding, position x y z,
        // swipe mask, motion, flavor, progress.
        append(UInt32(40), to: &bytes)
        append(UInt32(fluidTouchGesture), to: &bytes)
        append(UInt32(event.phase.rawValue) << 24, to: &bytes)
        append(UInt32(0), to: &bytes)
        append(UInt32(0), to: &bytes)
        append(UInt32(0), to: &bytes)
        append(UInt32(0), to: &bytes)
        append(UInt32(0), to: &bytes)
        append(motion(event.motion), to: &bytes)
        append(dockPrimaryFlavor, to: &bytes)
        append(fixed(event.progress), to: &bytes)
        if hasVelocity {
            // The velocity: size, type, options, depth 1 and padding, velocity x y z.
            append(UInt32(28), to: &bytes)
            append(UInt32(9), to: &bytes)
            append(UInt32(0), to: &bytes)
            append(UInt32(1), to: &bytes)
            append(event.motion == .horizontal ? fixed(event.velocity) : 0, to: &bytes)
            append(event.motion == .vertical ? fixed(event.velocity) : 0, to: &bytes)
            append(UInt32(0), to: &bytes)
        }
        return bytes
    }

    /// A value that is not zero must stay not zero, because the Dock reads the sign of the smallest progress.
    static func fixed(_ value: Double) -> UInt32 {
        let clamped = max(min(value, 32767), -32767)
        var raw = Int32(clamped * 65536)
        if raw == 0, value != 0 { raw = value > 0 ? 1 : -1 }
        return UInt32(bitPattern: raw)
    }

    private static func append<Value: FixedWidthInteger>(_ value: Value, to bytes: inout [UInt8]) {
        withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }

    private typealias CreateWithBytes = @convention(c) (CFAllocator?, UnsafeRawPointer, CFIndex) -> Unmanaged<CFTypeRef>?
    private typealias SetIOHIDEvent = @convention(c) (CGEvent, CFTypeRef) -> Void

    private static let createWithBytes: CreateWithBytes? = symbol("/System/Library/Frameworks/IOKit.framework/IOKit", "IOHIDEventCreateWithBytes")
    private static let setIOHIDEvent: SetIOHIDEvent? = symbol("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", "SLEventSetIOHIDEvent")

    /// False when this macOS lacks one of the private functions. Then the app uses the keyboard shortcuts.
    static var isAvailable: Bool { createWithBytes != nil && setIOHIDEvent != nil }

    static func post(_ event: Event) {
        cgEvent(for: event)?.post(tap: .cgSessionEventTap)
    }

    static func cgEvent(for event: Event) -> CGEvent? {
        guard let createWithBytes, let setIOHIDEvent, let cgEvent = CGEvent(source: nil) else { return nil }
        cgEvent.setIntegerValueField(typeField, value: dockControl)
        cgEvent.setIntegerValueField(hidTypeField, value: fluidTouchGesture)
        cgEvent.setIntegerValueField(phaseField, value: Int64(event.phase.rawValue))
        cgEvent.setIntegerValueField(motionField, value: Int64(motion(event.motion)))
        cgEvent.setDoubleValueField(progressField, value: event.progress)
        if event.velocity != 0 { cgEvent.setDoubleValueField(event.motion == .horizontal ? velocityXField : velocityYField, value: event.velocity) }
        cgEvent.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let bytes = bytes(for: event, timestamp: mach_absolute_time())
        guard let hid = bytes.withUnsafeBytes({ createWithBytes(nil, $0.baseAddress!, $0.count) })?.takeRetainedValue() else {
            log("dock swipe: cannot make the HID event")
            return nil
        }
        setIOHIDEvent(cgEvent, hid)
        return cgEvent
    }

    private static func symbol<Function>(_ path: String, _ name: String) -> Function? {
        guard let handle = dlopen(path, RTLD_LAZY), let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: Function.self)
    }
}
