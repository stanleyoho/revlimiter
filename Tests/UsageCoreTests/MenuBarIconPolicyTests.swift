import Foundation
import Testing
import UsageCore

@Suite struct MenuBarIconPolicyTests {
    private let both = MenuBarIconPolicy(showMenuBarIcon: true, showFloatingPill: true)
    private let icon = MenuBarIconPolicy(showMenuBarIcon: true, showFloatingPill: false)
    private let pill = MenuBarIconPolicy(showMenuBarIcon: false, showFloatingPill: true)
    private let neither = MenuBarIconPolicy(showMenuBarIcon: false, showFloatingPill: false)

    @Test func visibility() {
        #expect(both.isInserted)
        #expect(icon.isInserted)
        #expect(!pill.isInserted)
        #expect(neither.isInserted)
    }

    @Test func ignoredWrites() {
        #expect(pill.removal(for: false) == nil)
        #expect(both.removal(for: true) == nil)
        #expect(pill.removal(for: true) == nil)
    }

    @Test func removalRestoresAccess() {
        #expect(both.removal(for: false) == pill)
        #expect(icon.removal(for: false) == pill)
        #expect(neither.removal(for: false) == pill)
    }

    private func afterRemoval() -> MenuBarIconPolicy.TerminationGuard {
        var guardState = MenuBarIconPolicy.TerminationGuard()
        guardState.recordRemoval(at: 10)
        return guardState
    }

    @Test func cancellationWindow() {
        var state = afterRemoval()
        let immediate = state.shouldCancel(at: 10, hasQuitReason: false)
        #expect(immediate)
        let repeated = state.shouldCancel(at: 10.1, hasQuitReason: false)
        #expect(!repeated)
        state = afterRemoval()
        let boundary = state.shouldCancel(at: 11, hasQuitReason: false)
        #expect(boundary)
        state = afterRemoval()
        let expired = state.shouldCancel(at: 11.01, hasQuitReason: false)
        #expect(!expired)
        state = afterRemoval()
        let backwards = state.shouldCancel(at: 9, hasQuitReason: false)
        #expect(!backwards)
    }

    @Test func explicitQuit() {
        var state = MenuBarIconPolicy.TerminationGuard()
        let unmarked = state.shouldCancel(at: 10, hasQuitReason: false)
        #expect(!unmarked)
        state = afterRemoval()
        state.clear()
        let panelQuit = state.shouldCancel(at: 10.5, hasQuitReason: false)
        #expect(!panelQuit)
    }

    private func makeEvent(eventClass: AEEventClass = kCoreEventClass,
                           id: AEEventID = kAEQuitApplication) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(eventClass: eventClass, eventID: id, targetDescriptor: nil,
                               returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    }

    @Test(arguments: [kAEReallyLogOut, kAERestart, kAEShutDown])
    func systemQuit(reason: OSType) {
        let event = makeEvent()
        event.setAttribute(NSAppleEventDescriptor(enumCode: reason), forKeyword: kAEQuitReason)
        let hasReason = MenuBarIconPolicy.hasQuitReason(event)
        #expect(hasReason)
        var state = afterRemoval()
        let systemQuitCancelled = state.shouldCancel(at: 10.5, hasQuitReason: hasReason)
        #expect(!systemQuitCancelled)
    }

    @Test func quitParameter() {
        let event = makeEvent()
        event.setParam(NSAppleEventDescriptor(enumCode: kAEReallyLogOut), forKeyword: kAEQuitReason)
        #expect(MenuBarIconPolicy.hasQuitReason(event))
    }

    @Test func unrelatedEvents() {
        #expect(!MenuBarIconPolicy.hasQuitReason(nil))
        #expect(!MenuBarIconPolicy.hasQuitReason(makeEvent()))
        let reason = NSAppleEventDescriptor(enumCode: kAEShutDown)
        let otherID = makeEvent(id: kAEOpenApplication)
        otherID.setAttribute(reason, forKeyword: kAEQuitReason)
        #expect(!MenuBarIconPolicy.hasQuitReason(otherID))
        let otherClass = makeEvent(eventClass: kAECoreSuite)
        otherClass.setParam(reason, forKeyword: kAEQuitReason)
        #expect(!MenuBarIconPolicy.hasQuitReason(otherClass))
    }
}
