import Testing
import Foundation
@testable import UsageCore

@Suite struct DisplayTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func limit(_ id: String, _ group: LimitGroup, _ pct: Double, reset: Date? = nil) -> UsageLimit {
        UsageLimit(id: id, label: id, group: group, percentUsed: pct, resetsAt: reset)
    }

    func state(_ provider: ProviderID, _ limits: [UsageLimit]) -> ProviderState {
        ProviderState(
            snapshot: ProviderSnapshot(provider: provider, planBadge: nil, limits: limits, fetchedAt: now, note: nil),
            lastSuccess: now)
    }

    @Test func elapsedFractionUsesRemainingTime() throws {
        var weekly = limit("weekly", .weekly, 28, reset: now.addingTimeInterval(2 * 86400 + 16 * 3600))
        weekly.windowSeconds = 604800
        let elapsed = try #require(DisplayModel.elapsedFraction(weekly, now: now))
        #expect(abs(elapsed - 0.619047619) < 0.000001)
    }

    @Test func elapsedFractionIgnoresPassedAndCurrentReset() {
        var row = limit("weekly", .weekly, 28, reset: now)
        row.windowSeconds = 604800
        #expect(DisplayModel.elapsedFraction(row, now: now) == nil)
        row.resetsAt = now.addingTimeInterval(-1)
        #expect(DisplayModel.elapsedFraction(row, now: now) == nil)
    }

    @Test func elapsedFractionRequiresWindowSeconds() {
        let row = limit("session", .session, 28, reset: now.addingTimeInterval(3600))
        #expect(DisplayModel.elapsedFraction(row, now: now) == nil)
    }

    @Test func elapsedFractionRequiresResetTime() {
        var row = limit("session", .session, 28)
        row.windowSeconds = 18000
        #expect(DisplayModel.elapsedFraction(row, now: now) == nil)
    }

    @Test func elapsedFractionClampsAfterClockMovesBackward() {
        var row = limit("session", .session, 28, reset: now.addingTimeInterval(19000))
        row.windowSeconds = 18000
        #expect(DisplayModel.elapsedFraction(row, now: now) == 0)
    }

    @Test func elapsedFractionRejectsNonpositiveWindows() {
        var row = limit("session", .session, 28, reset: now.addingTimeInterval(3600))
        for seconds in [0, -1] {
            row.windowSeconds = seconds
            #expect(DisplayModel.elapsedFraction(row, now: now) == nil)
        }
    }

    @Test func statusMessageExplainsUnavailableEndpointsAndMissingSetup() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cases: [(ProviderError, String)] = [
            (.http(404), "Data format changed; update Revlimiter"),
            (.http(410), "Data format changed; update Revlimiter"),
            (.formatChanged("schema"), "Data format changed; update Revlimiter"),
            (.http(500), "Can't read right now; retrying soon"),
            (.network("offline"), "Can't read right now; retrying soon"),
            (.notSetUp, "Not set up on this Mac"),
            (.authExpired, "Signed out: open codex once to fix"),
        ]
        for (error, message) in cases {
            #expect(DisplayModel.statusMessage(for: error, provider: .codex,
                                               nextAttemptAt: nil, now: now) == message)
        }
    }

    @Test func geminiStatusMessages() {
        let messages: [(ProviderError, String)] = [
            (.authExpired, "Run agy in Terminal and sign in"),
            (.notSetUp, "Install the Antigravity CLI (agy) to read usage"),
            (.outdatedTool, "Update the Antigravity CLI (1.5.22 or later)"),
        ]
        for (error, text) in messages {
            #expect(DisplayModel.statusMessage(for: error, provider: .antigravity,
                                               nextAttemptAt: nil, now: now) == text)
        }
    }

    @Test func rateLimitMessage() {
        #expect(DisplayModel.rateLimitMessage(nextAttemptAt: now.addingTimeInterval(61), now: now) == "Rate limited; retrying in about 2 min")
        #expect(DisplayModel.rateLimitMessage(nextAttemptAt: now.addingTimeInterval(60), now: now) == "Rate limited; retrying in about 1 min")
        #expect(DisplayModel.rateLimitMessage(nextAttemptAt: now.addingTimeInterval(5), now: now) == "Rate limited; retrying in about 1 min")
        #expect(DisplayModel.rateLimitMessage(nextAttemptAt: now.addingTimeInterval(-10), now: now) == "Rate limited; retrying in about 1 min")
        #expect(DisplayModel.rateLimitMessage(nextAttemptAt: nil, now: now) == "Can't read right now; retrying soon")
    }

    @Test func displaysSessionAndWeeklyPair() {
        let states = [ProviderID.codex: state(.codex, [
            limit("s", .session, 8), limit("w1", .weekly, 10), limit("w2", .weekly, 92),
        ])]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now)
        #expect(items == [MenuBarItem(provider: .codex, text: "8/92", severity: .warning)])
    }

    @Test func singleWindow() {
        let states = [ProviderID.codex: state(.codex, [limit("w", .weekly, 30)])]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now)
        #expect(items == [MenuBarItem(provider: .codex, text: "30", severity: .normal)])
    }

    @Test func skipsProviderWithoutSnapshot() {
        let states: [ProviderID: ProviderState] = [
            .codex: state(.codex, [limit("s", .session, 5)]),
            .antigravity: ProviderState(),
        ]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now)
        #expect(items.map(\.provider) == [.codex])
    }

    @Test func staleProviderMarked() {
        func item(age: TimeInterval) -> MenuBarItem? {
            let st = ProviderState(
                snapshot: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [limit("s", .session, 5)],
                                           fetchedAt: now, note: nil),
                lastSuccess: now.addingTimeInterval(-age))
            return DisplayModel.menuBarItems([.codex: st], warn: 80, critical: 95, now: now).first
        }
        #expect(item(age: 121)?.isStale == true)
        #expect(item(age: 120)?.isStale == false)
    }

    @Test func passedResetCountsAsZero() {
        let states = [ProviderID.codex: state(.codex, [
            limit("s", .session, 8),
            limit("w", .weekly, 92, reset: now.addingTimeInterval(-60)),
        ])]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now)
        #expect(items == [MenuBarItem(provider: .codex, text: "8/0", severity: .normal)])
    }

    @Test func otherGroupAndEmptyAreSkipped() {
        let states = [ProviderID.antigravity: state(.antigravity, [limit("m", .other, 99)])]
        #expect(DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now).isEmpty)
    }

    @Test func pillShowsHighestWithPercent() {
        let states = [ProviderID.codex: state(.codex, [
            limit("s", .session, 8), limit("w1", .weekly, 10), limit("w2", .weekly, 92),
        ])]
        let items = DisplayModel.pillItems(states, warn: 80, critical: 90, now: now)
        #expect(items == [PillItem(provider: .codex, text: "92%", severity: .critical, isStale: false)])
    }

    @Test func pillMatchesMenuBarProvidersAndSeverity() {
        let stale = ProviderState(
            snapshot: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [limit("w", .weekly, 85)],
                                       fetchedAt: now, note: nil),
            lastSuccess: now.addingTimeInterval(-500))
        let states: [ProviderID: ProviderState] = [
            .codex: stale,
            .antigravity: state(.antigravity, [limit("s", .session, 8), limit("w", .weekly, 50)]),
        ]
        let bar = DisplayModel.menuBarItems(states, warn: 80, critical: 90, now: now)
        let pill = DisplayModel.pillItems(states, warn: 80, critical: 90, now: now)
        #expect(pill.map(\.provider) == bar.map(\.provider))
        #expect(pill.map(\.severity) == bar.map(\.severity))
        #expect(pill.map(\.isStale) == bar.map(\.isStale))
        #expect(pill.count == 2)
    }

    @Test func pillUsesEffectivePercent() {
        let states = [ProviderID.codex: state(.codex, [
            limit("s", .session, 12),
            limit("w", .weekly, 70, reset: now.addingTimeInterval(-60)),
        ])]
        #expect(DisplayModel.pillItems(states, warn: 80, critical: 90, now: now).first?.text == "12%")
    }

    @Test func pillRoundsLikeMenuBar() {
        let states = [ProviderID.codex: state(.codex, [limit("s", .session, 12.5)])]
        #expect(DisplayModel.pillItems(states, warn: 80, critical: 90, now: now).first?.text == "13%")
    }

    @Test func mostCriticalPicksMax() {
        let snap = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [
            limit("a", .session, 8), limit("b", .weekly, 92), limit("c", .weekly, 40),
        ], fetchedAt: now, note: nil)
        #expect(DisplayModel.mostCritical(snap, now: now)?.id == "b")
    }

    @Test func mostCriticalTieBreaksByEarliestReset() {
        let snap = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [
            limit("none", .weekly, 50),
            limit("late", .weekly, 50, reset: now.addingTimeInterval(7200)),
            limit("soon", .weekly, 50, reset: now.addingTimeInterval(60)),
        ], fetchedAt: now, note: nil)
        #expect(DisplayModel.mostCritical(snap, now: now)?.id == "soon")
    }

    @Test func mostCriticalIgnoresPassedReset() {
        let snap = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [
            limit("weekly", .weekly, 92, reset: now.addingTimeInterval(-60)),
            limit("session", .session, 40, reset: now.addingTimeInterval(3600)),
        ], fetchedAt: now, note: nil)
        #expect(DisplayModel.mostCritical(snap, now: now)?.id == "session")
    }

    @Test func mostCriticalReturnsEffectivePercent() {
        let snap = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [
            limit("session", .session, 0),
            limit("weekly", .weekly, 92, reset: now.addingTimeInterval(-60)),
        ], fetchedAt: now, note: nil)
        #expect(DisplayModel.mostCritical(snap, now: now)?.percentUsed == 0)
    }

    @Test func mostCriticalEmptyIsNil() {
        let snap = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: now, note: nil)
        #expect(DisplayModel.mostCritical(snap, now: now) == nil)
    }

    @Test func roundsHalfAwayFromZero() {
        let states = [ProviderID.codex: state(.codex, [limit("w", .weekly, 29.5)])]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now)
        #expect(items.first?.text == "30")
    }

    @Test func splitByModelKeepsOrder() {
        let s = limit("session", .session, 8)
        let w = limit("weekly_all", .weekly, 10)
        var f = limit("weekly_scoped:Fable", .weekly, 12); f.model = "Fable"
        var o = limit("weekly_scoped", .weekly, 3); o.model = "Other models"
        let split = DisplayModel.splitByModel([s, f, w, o])
        #expect(split.general.map(\.id) == ["session", "weekly_all"])
        #expect(split.modelScoped.map(\.id) == ["weekly_scoped:Fable", "weekly_scoped"])
        #expect(DisplayModel.splitByModel([s, w]).modelScoped.isEmpty)
    }

    @Test func hiddenProviderSkippedInMenuBar() {
        let states = [
            ProviderID.codex: state(.codex, [limit("s", .session, 5)]),
            .antigravity: state(.antigravity, [limit("s", .session, 7)]),
        ]
        let items = DisplayModel.menuBarItems(states, warn: 80, critical: 95, now: now, hidden: [.antigravity])
        #expect(items.map(\.provider) == [.codex])
    }

    @Test func hiddenProviderSkippedInPill() {
        let states = [
            ProviderID.codex: state(.codex, [limit("s", .session, 5)]),
            .antigravity: state(.antigravity, [limit("s", .session, 7)]),
        ]
        let items = DisplayModel.pillItems(states, warn: 80, critical: 95, now: now, hidden: [.antigravity])
        #expect(items.map(\.provider) == [.codex])
    }

    @Test func glyphRule() {
        #expect(DisplayModel.showsGlyph(showUsage: false, hidden: []))
        #expect(!DisplayModel.showsGlyph(showUsage: true, hidden: []))
        #expect(!DisplayModel.showsGlyph(showUsage: true, hidden: [.codex]))
        #expect(DisplayModel.showsGlyph(showUsage: true, hidden: Set(ProviderID.allCases)))
        #expect(DisplayModel.allHidden(Set(ProviderID.allCases)))
        #expect(!DisplayModel.allHidden([.codex]))
    }
}
