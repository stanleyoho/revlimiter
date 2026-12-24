import Testing
import Foundation
@testable import UsageCore

@Suite struct ModelTests {
    @Test func usageLimitDecodesOldJSONWithoutWindowSeconds() throws {
        let data = Data(#"{"id":"weekly","label":"Weekly","group":"weekly","percentUsed":28,"resetsAt":"2026-12-26T22:00:00Z"}"#.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let limit = try decoder.decode(UsageLimit.self, from: data)
        #expect(limit.windowSeconds == nil)
        #expect(limit.percentUsed == 28)
        #expect(limit.resetsAt == DateParsing.iso8601("2026-12-26T22:00:00Z"))
    }

    @Test func usageLimitWindowSecondsSurvivesJSONRoundTrip() throws {
        let limit = UsageLimit(id: "session", label: "5-hour", group: .session, percentUsed: 85,
                               resetsAt: Date(timeIntervalSince1970: 1_800_000_000), windowSeconds: 18000)
        let data = try JSONEncoder().encode(limit)
        let decoded = try JSONDecoder().decode(UsageLimit.self, from: data)
        #expect(decoded == limit)
    }

    @Test func onlySupportedLimitsProvidersAreRecognized() {
        #expect(ProviderID(rawValue: "claude") == .claude)
        #expect(ProviderID.allCases == [.claude, .codex, .antigravity])
    }

    @Test func severityBoundaries() {
        #expect(Severity.of(79.9, warn: 80, critical: 95) == .normal)
        #expect(Severity.of(80, warn: 80, critical: 95) == .warning)
        #expect(Severity.of(95, warn: 80, critical: 95) == .critical)
    }

    @Test(arguments: ["en", "zh-Hant"])
    func resetFormatterUsesLocalizedUnits(language: String) {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let locale = Locale(identifier: language)
        let expected = language == "en" ? ["3d 2h", "2h 7m", "7m", "<1m"] : ["3天2時", "2時7分", "7分", "<1分"]
        let seconds: [TimeInterval] = [3 * 86400 + 2 * 3600, 2 * 3600 + 7 * 60, 7 * 60, 30]
        let formatted = seconds.map {
            ResetFormatter.short(from: now, to: now.addingTimeInterval($0), locale: locale)
        }
        #expect(formatted == expected)
    }

    @Test func resetFormatterTruncatesBeforeFormatting() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let locale = Locale(identifier: "en")
        let cases: [(seconds: Int, expected: String)] = [
            (3 * 86400 + 2 * 3600 + 59 * 60, "3d 2h"),
            (86400 + 23 * 3600 + 40 * 60, "1d 23h"),
            (2 * 3600 + 7 * 60 + 59, "2h 7m"),
        ]
        for (seconds, expected) in cases {
            let reset = now.addingTimeInterval(TimeInterval(seconds))
            #expect(ResetFormatter.short(from: now, to: reset, locale: locale) == expected, "seconds: \(seconds)")
        }
    }

    @Test func resetFormatterHandlesMissingAndPastReset() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ResetFormatter.short(from: now, to: now.addingTimeInterval(-1)) == String(localized: "Reset"))
        #expect(ResetFormatter.short(from: now, to: nil) == "—")
    }

    @Test func userAgentUsesBundleVersionOrDevelopmentFallback() {
        #expect(AppIdentity.userAgent(infoDictionary: ["CFBundleShortVersionString": "1.0.0",
                                                       "CFBundleVersion": "42"]) == "Revlimiter/1.0.0")
        #expect(AppIdentity.userAgent(infoDictionary: ["CFBundleVersion": "42"]) == "Revlimiter/dev")
        #expect(AppIdentity.userAgent(infoDictionary: nil) == "Revlimiter/dev")
    }

    @Test func iso8601Forms() {
        #expect(DateParsing.iso8601("2026-11-17T06:49:59.980953+00:00") != nil)
        #expect(DateParsing.iso8601("2026-11-18T08:00:00+00:00") == Date(timeIntervalSince1970: 1794988800))
        #expect(DateParsing.iso8601("2026-11-17T08:33:43Z") != nil)
        #expect(DateParsing.iso8601("garbage") == nil)
    }

    private func snapshot(at t: Date) -> ProviderSnapshot {
        ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: t, note: nil)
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

        state.apply(.failure(.outdatedTool), at: t0.addingTimeInterval(45))
        #expect(state.consecutiveFailures == 2)
        #expect(state.lastError == .outdatedTool)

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
