import CoreGraphics
import Testing
@testable import NativeTouch

private let touchScreen = DiagnosticInfo.Usage(page: 0x0D, usage: 0x04)
private let mouse = DiagnosticInfo.Usage(page: 0x01, usage: 0x02)

private func device(primary: DiagnosticInfo.Usage?, pairs: [DiagnosticInfo.Usage], descriptor: [UInt8] = [],
                    displays: [String?] = []) -> DiagnosticInfo.Device {
    DiagnosticInfo.Device(
        vendorID: 0x222a, productID: 0x0001, product: "Touch Panel", manufacturer: nil, transport: "USB",
        primaryUsage: primary, usagePairs: pairs, maxInputReportSize: 64, maxFeatureReportSize: 258,
        reportDescriptor: descriptor, eventServiceDisplays: displays)
}

private let info = DiagnosticInfo(
    app: "TouchBind 0.1.0", system: "macOS Version 27.2.1 (Build 26B131)", status: "Active: native touch", isBound: true,
    devices: [
        device(primary: touchScreen, pairs: [touchScreen, mouse], descriptor: (0..<33).map(UInt8.init),
               displays: ["00000000-0000-4000-8000-0000000000A2", nil]),
        device(primary: mouse, pairs: [mouse, touchScreen], descriptor: [UInt8](repeating: 0xab, count: 32)),
    ],
    screens: [
        .init(name: "Built-in Retina Display", number: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), rotation: 0,
              uuid: "00000000-0000-4000-8000-0000000000A1"),
        .init(name: "PM161QT", number: 3, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080), rotation: 90, uuid: nil),
    ])

@Test func writesTheReportForAnIssue() {
    #expect(info.text == """
        TouchBind 0.1.0
        macOS Version 27.2.1 (Build 26B131)
        Status: Active: native touch
        Binding in place: yes

        Digitizer 1
          Vendor ID: 0x222a
          Product ID: 0x0001
          Product: Touch Panel
          Manufacturer: unknown
          Transport: USB
          Primary usage: 0x0d/0x04
          Usage pairs: 0x0d/0x04 0x01/0x02
          Max input report size: 64
          Max feature report size: 258
          Event service 1 displayUUID: 00000000-0000-4000-8000-0000000000A2
          Event service 2 displayUUID: not set
          Report descriptor: 33 bytes
            00 01 02 03 04 05 06 07 08 09 0a 0b 0c 0d 0e 0f 10 11 12 13 14 15 16 17 18 19 1a 1b 1c 1d 1e 1f
            20

        Digitizer 2
          Vendor ID: 0x222a
          Product ID: 0x0001
          Product: Touch Panel
          Manufacturer: unknown
          Transport: USB
          Primary usage: 0x01/0x02
          Usage pairs: 0x01/0x02 0x0d/0x04
          Max input report size: 64
          Max feature report size: 258
          Event service: none
          Report descriptor: 32 bytes
            ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab

        Screen 1
          Name: Built-in Retina Display
          Number: 1
          Frame: origin 0, 0 size 1512 x 982
          Rotation: 0
          UUID: 00000000-0000-4000-8000-0000000000A1

        Screen 2
          Name: PM161QT
          Number: 3
          Frame: origin -1920, -98 size 1920 x 1080
          Rotation: 90
          UUID: unknown

        """)
}

@Test func neverWritesASerialNumber() {
    #expect(!info.text.lowercased().contains("serial"))
}

@Test func saysSoWhenNoDigitizerIsConnected() {
    var empty = info
    empty.devices = []
    #expect(empty.text.contains("\n\nNo USB digitizer\n\nScreen 1\n"))
}

@Test func aTouchScreenInAnyUsagePairIsADigitizer() {
    #expect(device(primary: touchScreen, pairs: []).isDigitizer)
    #expect(device(primary: DiagnosticInfo.Usage(page: 0x0D, usage: 0x05), pairs: []).isDigitizer)
    #expect(device(primary: mouse, pairs: [mouse, touchScreen]).isDigitizer)
    #expect(!device(primary: mouse, pairs: [mouse]).isDigitizer)
}
