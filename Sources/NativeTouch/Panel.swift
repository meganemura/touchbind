// What the app knows about the Acer PM161QT A1 panel: its USB identity, its display name and its report layout.
// Another panel needs its own values here. Nothing else in the app is specific to this panel.
import CoreGraphics

enum Panel {
    static let vendorID = 0x222a
    static let productID = 0x0001
    /// A part of the localized name of the display of the panel.
    private static let displayName = "PM161QT"
    /// The feature report that the host must read before the panel sends multi-touch reports.
    static let certificationReport: CFIndex = 6
    static let certificationLength = 258

    static func isDisplay(named screenName: String) -> Bool { screenName.contains(displayName) }
}

struct Contact: Equatable {
    let id: Int
    /// 0...1 on both axes, from the top left of the panel.
    let position: CGPoint
}

/// A contact placed on the global display space.
struct Finger: Equatable {
    let id: Int
    let point: CGPoint
}

/// The multi-touch report (ID 4). After the switch to multi-touch, the digitizer interface sends only this report.
/// The byte offsets come from the report descriptor of the panel.
enum PanelReport {
    static let id: UInt8 = 4
    static let logicalMaximum = 9600.0
    static let contactSlots = 10
    static let bytesPerContact = 5
    static let contactCountOffset = 55

    /// The touching contacts, or nil for a report of another kind.
    /// It reads the bytes in place, so a report from the HID callback needs no copy.
    static func contacts<Bytes: RandomAccessCollection>(in bytes: Bytes) -> [Contact]? where Bytes.Element == UInt8, Bytes.Index == Int {
        guard bytes.first == id, bytes.count > contactCountOffset else { return nil }
        func byte(_ offset: Int) -> UInt8 { bytes[bytes.startIndex + offset] }
        func axis(_ low: Int) -> Double { min(Double(UInt16(byte(low)) | UInt16(byte(low + 1)) << 8) / logicalMaximum, 1) }
        let reported = min(Int(byte(contactCountOffset)), contactSlots)
        return (0..<reported).compactMap { slot in
            let start = 1 + slot * bytesPerContact
            guard byte(start) & 0x40 != 0 else { return nil }
            return Contact(id: Int(byte(start) & 0x3f), position: CGPoint(x: axis(start + 1), y: axis(start + 3)))
        }
    }
}

/// Places panel positions on the global display space. It assumes an unrotated display.
struct PanelMapping: Equatable {
    let displayBounds: CGRect

    // The far edge belongs to the next display, so the last point is one inside the bounds.
    func fingers(for contacts: [Contact]) -> [Finger] {
        contacts.map { contact in
            Finger(id: contact.id, point: CGPoint(x: displayBounds.minX + contact.position.x * (displayBounds.width - 1),
                                                  y: displayBounds.minY + contact.position.y * (displayBounds.height - 1)))
        }
    }
}
