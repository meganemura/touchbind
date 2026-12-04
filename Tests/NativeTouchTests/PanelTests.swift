import CoreGraphics
import Testing
@testable import NativeTouch

private func multiTouchReport(_ contacts: [(id: UInt8, down: Bool, x: UInt16, y: UInt16)]) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: 64)
    bytes[0] = 4
    for (slot, contact) in contacts.enumerated() {
        let start = 1 + slot * 5
        bytes[start] = contact.id | (contact.down ? 0x40 : 0)
        bytes[start + 1] = UInt8(contact.x & 0xff)
        bytes[start + 2] = UInt8(contact.x >> 8)
        bytes[start + 3] = UInt8(contact.y & 0xff)
        bytes[start + 4] = UInt8(contact.y >> 8)
    }
    bytes[55] = UInt8(contacts.count)
    return bytes
}

@Test func decodesTouchingContactsOnly() {
    let contacts = PanelReport.contacts(in: multiTouchReport([(3, true, 4800, 9600), (7, false, 10, 10)]))
    #expect(contacts == [Contact(id: 3, position: CGPoint(x: 0.5, y: 1))])
}

@Test func decodesTenContacts() {
    let contacts = (0..<10).map { (id: UInt8($0), down: true, x: UInt16($0) * 960, y: UInt16(0)) }
    #expect(PanelReport.contacts(in: multiTouchReport(contacts))?.map(\.id) == Array(0..<10))
}

@Test func readsAReportInsideALargerBuffer() {
    let bytes = [0xff] + multiTouchReport([(3, true, 9600, 0)])
    #expect(PanelReport.contacts(in: bytes[1...]) == [Contact(id: 3, position: CGPoint(x: 1, y: 0))])
}

@Test func rejectsShortAndUnknownReports() {
    #expect(PanelReport.contacts(in: [UInt8]()) == nil)
    #expect(PanelReport.contacts(in: [4, 0x40]) == nil)
    #expect(PanelReport.contacts(in: [5, 1, 0xc0, 0x12, 0, 0]) == nil)
}

@Test func mapsOntoDisplayWithNegativeOrigin() {
    let mapping = PanelMapping(displayBounds: CGRect(x: -1920, y: 100, width: 1920, height: 1080))
    let mapped = mapping.fingers(for: [Contact(id: 0, position: .zero), Contact(id: 1, position: CGPoint(x: 1, y: 1))])
    #expect(mapped == [Finger(id: 0, point: CGPoint(x: -1920, y: 100)), Finger(id: 1, point: CGPoint(x: -1, y: 1179))])
}
