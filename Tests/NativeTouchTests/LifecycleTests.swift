import Testing
@testable import NativeTouch

private func started(display: String? = "A") -> Lifecycle {
    var lifecycle = Lifecycle()
    _ = lifecycle.handle(.permissions(granted: true))
    _ = lifecycle.handle(.display(display))
    return lifecycle
}

@Test func waitsForPermissionBeforeItWatchesThePanel() {
    var lifecycle = Lifecycle()
    #expect(lifecycle.phase == .waitingForPermission)
    #expect(lifecycle.handle(.panelConnected) == [])
    #expect(lifecycle.handle(.permissions(granted: true)) == [.watchPanel, .stopListening, .unbind])
    #expect(lifecycle.handle(.permissions(granted: true)) == [])
}

@Test func bindsWhenPanelAndDisplayArePresentAndListensOnlyAfterTheBinding() {
    var lifecycle = started()
    #expect(lifecycle.phase == .noPanel)
    #expect(lifecycle.handle(.panelConnected) == [.stopListening, .bind(display: "A")])
    #expect(lifecycle.phase == .connecting)
    #expect(lifecycle.handle(.bound) == [.listen])
    #expect(lifecycle.phase == .active)
    #expect(lifecycle.handle(.bound) == [])
}

@Test func aDisconnectKeepsTheBindingAndAReconnectBindsAgain() {
    var lifecycle = started()
    _ = lifecycle.handle(.panelConnected)
    _ = lifecycle.handle(.bound)
    #expect(lifecycle.handle(.panelDisconnected) == [.stopListening])
    #expect(lifecycle.phase == .noPanel)
    #expect(lifecycle.handle(.bound) == [])
    #expect(lifecycle.handle(.panelConnected) == [.stopListening, .bind(display: "A")])
}

@Test func losingTheDisplayUnbindsAndAnotherDisplayBindsAgain() {
    var lifecycle = started()
    _ = lifecycle.handle(.panelConnected)
    _ = lifecycle.handle(.bound)
    #expect(lifecycle.handle(.display(nil)) == [.stopListening, .unbind])
    #expect(lifecycle.phase == .noDisplay)
    #expect(lifecycle.handle(.display("B")) == [.stopListening, .bind(display: "B")])
    #expect(lifecycle.handle(.display("B")) == [])
}

@Test func anOpenFailureShowsUntilTheNextBinding() {
    var lifecycle = started()
    _ = lifecycle.handle(.panelConnected)
    _ = lifecycle.handle(.bound)
    #expect(lifecycle.handle(.openFailed(-536870207)) == [.stopListening])
    #expect(lifecycle.phase == .failed(-536870207))
    _ = lifecycle.handle(.panelDisconnected)
    _ = lifecycle.handle(.panelConnected)
    #expect(lifecycle.phase == .connecting)
}

@Test func losingPermissionStopsListening() {
    var lifecycle = started()
    _ = lifecycle.handle(.panelConnected)
    _ = lifecycle.handle(.bound)
    #expect(lifecycle.handle(.permissions(granted: false)) == [.stopListening])
    #expect(lifecycle.phase == .waitingForPermission)
}
