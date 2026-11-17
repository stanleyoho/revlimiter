import Testing
import Foundation
@testable import UsageCore

@Suite struct ModelTests {
    @Test func severityBoundaries() {
        #expect(Severity.of(79.9, warn: 80, critical: 95) == .normal)
        #expect(Severity.of(80, warn: 80, critical: 95) == .warning)
        #expect(Severity.of(95, warn: 80, critical: 95) == .critical)
    }

    @Test func resetFormatter() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(2 * 3600 + 10 * 60)) == "2h 10m")
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(6 * 86400 + 3 * 3600)) == "6d 3h")
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(45 * 60)) == "45m")
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(30)) == "<1m")
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(-1)) == "已 reset")
        #expect(ResetFormatter.short(from: now, to: nil) == "—")
    }

    @Test func iso8601Forms() {
        #expect(DateParsing.iso8601("2026-11-17T06:49:59.980953+00:00") != nil)
        #expect(DateParsing.iso8601("2026-11-18T08:00:00+00:00") == Date(timeIntervalSince1970: 1794988800))
        #expect(DateParsing.iso8601("2026-11-17T08:33:43Z") != nil)
        #expect(DateParsing.iso8601("garbage") == nil)
    }

    private func snapshot(at t: Date) -> ProviderSnapshot {
        ProviderSnapshot(provider: .claude, planBadge: nil, limits: [], fetchedAt: t, note: nil)
    }

    @Test func stateApply() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var state = ProviderState()
        let snap = snapshot(at: t0)
        state.apply(.success(snap), at: t0)
        #expect(state.snapshot == snap)

        state.apply(.failure(.authExpired), at: t0.addingTimeInterval(30))
        #expect(state.snapshot == snap)
        #expect(state.consecutiveFailures == 1)
        #expect(state.lastError == .authExpired)
        #expect(state.lastSuccess == t0)

        state.apply(.failure(.notRunning), at: t0.addingTimeInterval(45))
        #expect(state.consecutiveFailures == 2)
        #expect(state.lastError == .notRunning)

        let snap2 = snapshot(at: t0.addingTimeInterval(60))
        state.apply(.success(snap2), at: t0.addingTimeInterval(60))
        #expect(state.snapshot == snap2)
        #expect(state.lastSuccess == t0.addingTimeInterval(60))
        #expect(state.consecutiveFailures == 0)
        #expect(state.lastError == nil)
    }

    @Test func staleAfter120s() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var state = ProviderState()
        #expect(state.isStale(now: t0))
        state.apply(.success(snapshot(at: t0)), at: t0)
        #expect(!state.isStale(now: t0.addingTimeInterval(120)))
        #expect(state.isStale(now: t0.addingTimeInterval(121)))
    }
}
