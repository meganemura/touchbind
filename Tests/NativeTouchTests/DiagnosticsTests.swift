import CoreGraphics
import IOKit
import Testing
@testable import NativeTouch

private let touchScreen = DiagnosticInfo.Usage(page: 0x0D, usage: 0x04)
private let mouse = DiagnosticInfo.Usage(page: 0x01, usage: 0x02)

private func interface(primary: DiagnosticInfo.Usage?, pairs: [DiagnosticInfo.Usage], descriptor: [UInt8] = [],
                       eventServices: [DiagnosticInfo.EventServiceDisplay] = []) -> DiagnosticInfo.Interface {
    DiagnosticInfo.Interface(
        vendorID: 0x222a, productID: 0x0001, product: "Touch Panel", manufacturer: nil, transport: "USB",
        primaryUsage: primary, usagePairs: pairs, maxInputReportSize: 64, maxFeatureReportSize: 258,
        reportDescriptor: descriptor, eventServices: eventServices)
}

private func reports(_ counts: [UInt8: Int]) -> ReportCounts {
    var reports = ReportCounts()
    for (id, count) in counts {
        for _ in 0..<count { reports.count(id) }
    }
    return reports
}

private let info = DiagnosticInfo(
    app: "TouchBind 0.1.0", system: "macOS Version 27.2.1 (Build 26B131)", status: "Active: native touch", isBound: true,
    certification: .failed(IOReturn(bitPattern: 0xe00002d6), tries: 3), reports: reports([4: 1234, 1: 2]), gesturesOn: true,
    gestures: GestureSettings(threeFingers: .init(horizontal: .off, vertical: .off), fourFingers: .init(horizontal: .spaces, vertical: .missionControl),
                              missionControlEnabled: true, appExposeEnabled: false),
    devices: [
        DiagnosticInfo.USBDevice(interfaces: [
            interface(primary: mouse, pairs: [mouse], descriptor: [UInt8](repeating: 0xab, count: 32), eventServices: [.notSet]),
            interface(primary: touchScreen, pairs: [touchScreen, mouse], descriptor: (0..<33).map(UInt8.init),
                      eventServices: [.screen(1), .noScreen]),
        ]),
    ],
    screens: [
        .init(name: "Built-in Retina Display", number: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), rotation: 0),
        .init(name: "PM161QT A1", number: 3, frame: CGRect(x: -1920, y: -98, width: 1920, height: 1080), rotation: 90),
    ])

@Test func writesTheReportForAnIssue() {
    #expect(info.text == """
        TouchBind 0.1.0
        macOS Version 27.2.1 (Build 26B131)
        Status: Active: native touch
        Binding in place: yes
        Certification read: failed with IOReturn 0xe00002d6 on try 3
        Reports since launch: id 1 × 2, id 4 × 1234
        Trackpad gestures: on; 3 fingers horizontal off, vertical off; 4 fingers horizontal spaces, vertical missionControl; Mission Control on; App Exposé off

        USB device 1
          Interface 1
            Vendor ID: 0x222a
            Product ID: 0x0001
            Product: Touch Panel
            Manufacturer: unknown
            Transport: USB
            Primary usage: 0x01/0x02
            Usage pairs: 0x01/0x02
            Max input report size: 64
            Max feature report size: 258
            Event service 1 displayUUID: not set
            Report descriptor: 32 bytes
              ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab ab
          Interface 2
            Vendor ID: 0x222a
            Product ID: 0x0001
            Product: Touch Panel
            Manufacturer: unknown
            Transport: USB
            Primary usage: 0x0d/0x04
            Usage pairs: 0x0d/0x04 0x01/0x02
            Max input report size: 64
            Max feature report size: 258
            Event service 1 displayUUID: matches Screen 2
            Event service 2 displayUUID: does not match a screen
            Report descriptor: 33 bytes
              00 01 02 03 04 05 06 07 08 09 0a 0b 0c 0d 0e 0f 10 11 12 13 14 15 16 17 18 19 1a 1b 1c 1d 1e 1f
              20

        Screen 1
          Name: Built-in Retina Display
          Number: 1
          Frame: origin 0, 0 size 1512 x 982
          Rotation: 0
          Panel screen: no

        Screen 2
          Name: PM161QT A1
          Number: 3
          Frame: origin -1920, -98 size 1920 x 1080
          Rotation: 90
          Panel screen: yes

        """)
}

@Test func writesACertificationReadThatSucceededOrDidNotRun() {
    var read = info
    read.certification = .succeeded(length: 258, tries: 2)
    #expect(read.text.contains("\nCertification read: succeeded with length 258 on try 2\n"))
    read.certification = .notTried
    #expect(read.text.contains("\nCertification read: not tried\n"))
}

@Test func saysSoWhenNoReportArrived() {
    var quiet = info
    quiet.reports = ReportCounts()
    #expect(quiet.text.contains("\nReports since launch: none\n"))
}

@Test func neverWritesASerialNumber() {
    #expect(!info.text.lowercased().contains("serial"))
}

private func containsAUUID(_ text: String) -> Bool {
    text.range(of: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}", options: .regularExpression) != nil
}

@Test func theUUIDPatternFindsADisplayUUID() {
    #expect(containsAUUID("displayUUID: 0A1B2C3D-4E5F-4A6B-8C7D-0E1F2A3B4C5D"))
}

/// The real collection sees display UUIDs, because every screen has one and a bound panel carries one too.
@MainActor @Test func theCollectedInfoHasNoDisplayUUID() {
    let collected = DiagnosticInfo.collect(app: "TouchBind", status: "Active: native touch", isBound: true,
                                           certification: .notTried, reports: ReportCounts(), gesturesOn: true)
    #expect(!containsAUUID(collected.text))
    #expect(!containsAUUID(info.text))
}

@Test func saysSoWhenNoDigitizerIsConnected() {
    var empty = info
    empty.devices = []
    #expect(empty.text.contains("\n\nNo USB digitizer\n\nScreen 1\n"))
}

@Test func aTouchScreenInAnyUsagePairIsADigitizer() {
    #expect(interface(primary: touchScreen, pairs: []).isDigitizer)
    #expect(interface(primary: DiagnosticInfo.Usage(page: 0x0D, usage: 0x05), pairs: []).isDigitizer)
    #expect(interface(primary: mouse, pairs: [mouse, touchScreen]).isDigitizer)
    #expect(!interface(primary: mouse, pairs: [mouse]).isDigitizer)
}
