import Testing
import Foundation
@testable import UsageCore

private func snap(_ at: Date = Date(timeIntervalSince1970: 1000)) -> ProviderSnapshot {
    ProviderSnapshot(provider: .claude, planBadge: nil, limits: [], fetchedAt: at, note: nil)
}

/// Polls `condition` until it is true or `timeout` elapses. Returns whether it became true.
@MainActor
private func waitUntil(timeout: Duration = .seconds(5), poll: Duration = .milliseconds(10),
                       _ condition: () -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now >= deadline { return false }
        try await Task.sleep(for: poll)
    }
    return true
}

private final class PollFakeProvider: UsageProvider, @unchecked Sendable {
    let id: ProviderID = .claude
    private let lock = NSLock()
    private var calls = 0
    var callCount: Int { lock.withLock { calls } }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        let n = lock.withLock { calls += 1; return calls }
        if n == 1 { return snap(now) }
        throw .network("down")
    }
}

private final class PollScriptedProvider: UsageProvider, @unchecked Sendable {
    let id: ProviderID = .claude
    private let lock = NSLock()
    private var index = 0
    private let script: [Result<ProviderSnapshot, ProviderError>]
    init(_ script: [Result<ProviderSnapshot, ProviderError>]) { self.script = script }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        let next = lock.withLock { () -> Result<ProviderSnapshot, ProviderError> in
            defer { index += 1 }
            return script[min(index, script.count - 1)]
        }
        return try next.get()
    }
}

private final class PollIntervalSpy: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [(Int, TimeInterval?)] = []
    var calls: [(Int, TimeInterval?)] { lock.withLock { recorded } }
    func record(_ id: ProviderID, _ failures: Int, _ retryAfter: TimeInterval?) -> TimeInterval {
        lock.withLock { recorded.append((failures, retryAfter)) }
        return 0.02
    }
}

@Suite struct PollingTests {
    @Test func backoffSequence() {
        let got = (0...5).map { BackoffPolicy.interval(afterFailures: $0, retryAfter: nil) }
        #expect(got == [30, 60, 120, 240, 480, 600])
    }

    @Test func backoffFromClaudeBase() {
        let got = (0...4).map { BackoffPolicy.interval(afterFailures: $0, retryAfter: nil, base: 60) }
        #expect(got == [60, 120, 240, 480, 600])
    }

    @Test func baseIntervals() {
        #expect(BackoffPolicy.baseInterval(for: .claude) == 60)
        #expect(BackoffPolicy.baseInterval(for: .codex) == 30)
        #expect(BackoffPolicy.baseInterval(for: .antigravity) == 30)
    }

    @Test func initialDelayCases() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ProviderPoller.initialDelay(lastSuccess: nil, interval: 60, now: now) == 0)
        #expect(ProviderPoller.initialDelay(lastSuccess: now.addingTimeInterval(-20), interval: 60, now: now) == 40)
        #expect(ProviderPoller.initialDelay(lastSuccess: now.addingTimeInterval(-60), interval: 60, now: now) == 0)
        #expect(ProviderPoller.initialDelay(lastSuccess: now.addingTimeInterval(-500), interval: 60, now: now) == 0)
    }

    @Test func initialDelayClampsFutureTimestamp() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ProviderPoller.initialDelay(lastSuccess: now.addingTimeInterval(3600), interval: 60, now: now) == 60)
    }

    @MainActor @Test func restartWithFreshSnapshotDoesNotFetch() async throws {
        let store = UsageStore()
        store.restore([.claude: snap(Date())])
        let fake = PollCountingProvider(.network("down"))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 1.0 })
        poller.start()
        try await Task.sleep(for: .milliseconds(500))
        poller.stop()
        #expect(fake.callCount == 0)

        let fake2 = PollCountingProvider(.network("down"))
        let poller2 = ProviderPoller(providers: [fake2], store: UsageStore(), intervalProvider: { _, _, _ in 1.0 })
        poller2.start()
        // No snapshot => first fetch is immediate; wait on the condition, not a fixed sleep.
        let reached = try await waitUntil { fake2.callCount >= 1 }
        poller2.stop()
        #expect(reached)
    }

    @MainActor @Test func restoredProviderFetchesAfterDelay() async throws {
        let store = UsageStore()
        store.restore([.claude: snap(Date())])
        let fake = PollCountingProvider(.network("down"))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 1.0 })
        let startedAt = Date()
        poller.start()
        try await Task.sleep(for: .milliseconds(30))
        let next = try #require(store.states[.claude]?.nextAttemptAt)
        #expect(abs(next.timeIntervalSince(startedAt) - 1.0) < 0.1)
        try await Task.sleep(for: .milliseconds(70))
        // Absence check at ~100 ms; fetch is due at ~1.0 s (~900 ms margin).
        #expect(fake.callCount == 0)
        // Positive wait: 5 s default timeout is far above the 1.0 s delay.
        let reached = try await waitUntil { fake.callCount >= 1 }
        poller.stop()
        #expect(reached)
        // A failed first fetch must not clear the restored (stale) marker.
        #expect(store.states[.claude]?.isRestored == true)
    }

    @MainActor @Test func restartRespectsSavedNextAttempt() async throws {
        let store = UsageStore()
        store.restore([.claude: snap(Date(timeIntervalSinceNow: -3600))])
        store.restoreNextAttempts([.claude: Date(timeIntervalSinceNow: 1.0)])
        let fake = PollCountingProvider(.network("down"))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 0.3 })
        poller.start()
        try await Task.sleep(for: .milliseconds(200))
        // Absence check at ~200 ms; saved next attempt is ~1.0 s out (~800 ms margin).
        // If the saved time were ignored, the first fetch would be immediate.
        #expect(fake.callCount == 0)
        let reached = try await waitUntil { fake.callCount >= 1 }
        poller.stop()
        #expect(reached)
    }

    @MainActor @Test func savedNextAttemptWithoutSnapshotDelays() async throws {
        let store = UsageStore()
        store.restoreNextAttempts([.claude: Date(timeIntervalSinceNow: 1.0)])
        let fake = PollCountingProvider(.network("down"))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 0.3 })
        poller.start()
        try await Task.sleep(for: .milliseconds(200))
        // Absence check at ~200 ms; saved next attempt is ~1.0 s out (~800 ms margin).
        // If the saved time were ignored, the first fetch would be immediate.
        #expect(fake.callCount == 0)
        let reached = try await waitUntil { fake.callCount >= 1 }
        poller.stop()
        #expect(reached)
    }

    @Test func farFutureNextAttemptClamped() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let far = ProviderState(nextAttemptAt: now.addingTimeInterval(86_400))
        #expect(ProviderPoller.firstFetchDelay(state: far, interval: 60, now: now) == 600)
        let past = ProviderState(nextAttemptAt: now.addingTimeInterval(-50))
        #expect(ProviderPoller.firstFetchDelay(state: past, interval: 60, now: now) == 0)
        #expect(ProviderPoller.firstFetchDelay(state: nil, interval: 60, now: now) == 0)
        let restored = ProviderState(snapshot: snap(now), lastSuccess: now, isRestored: true,
                                     nextAttemptAt: now.addingTimeInterval(10))
        #expect(ProviderPoller.firstFetchDelay(state: restored, interval: 60, now: now) == 60)
    }

    @MainActor @Test func onScheduleNextFiresAfterFailure() async throws {
        let store = UsageStore()
        var fired: [ProviderID] = []
        store.onScheduleNext = { fired.append($0) }
        store.record(.claude, .failure(.network("down")), at: Date())
        store.scheduleNext(.claude, at: Date().addingTimeInterval(5))
        #expect(fired == [.claude])
        #expect(store.states[.claude]?.nextAttemptAt != nil)
    }

    @MainActor @Test func nextAttemptRecorded() async throws {
        let store = UsageStore()
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, r in r ?? 0.02 })
        poller.start()
        var resultTime: Date?
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(20))
            if store.states[.claude]?.lastError != nil { resultTime = Date(); break }
        }
        poller.stop()
        let t = try #require(resultTime)
        let next = try #require(store.states[.claude]?.nextAttemptAt)
        #expect(abs(next.timeIntervalSince(t) - 300) < 2)
    }

    @Test func retryAfterRespected() {
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 300) == 300)
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 5000) == 600)
    }

    @MainActor @Test func restoredStateIsStaleUntilSuccess() {
        let store = UsageStore()
        store.restore([.claude: snap(Date())])
        #expect(store.states[.claude]!.isStale(now: Date()))
        store.record(.claude, .success(snap(Date())), at: Date())
        #expect(!store.states[.claude]!.isStale(now: Date()))
    }

    @MainActor @Test func restoreDoesNotCallOnSnapshot() {
        let store = UsageStore()
        var count = 0
        store.onSnapshot = { _ in count += 1 }
        store.restore([.claude: snap()])
        #expect(count == 0)
    }

    @MainActor @Test func restoreSkipsProvidersWithState() {
        let store = UsageStore()
        let fresh = snap(Date(timeIntervalSince1970: 2000))
        store.record(.claude, .success(fresh), at: Date(timeIntervalSince1970: 2000))
        store.restore([.claude: snap(Date(timeIntervalSince1970: 1000))])
        #expect(store.states[.claude]?.snapshot == fresh)
        #expect(store.states[.claude]?.isRestored == false)
    }

    @MainActor @Test func storeKeepsLastGoodOnFailure() {
        let store = UsageStore()
        let good = snap()
        store.record(.claude, .success(good), at: Date(timeIntervalSince1970: 1000))
        store.record(.claude, .failure(.network("x")), at: Date(timeIntervalSince1970: 1030))
        #expect(store.states[.claude]?.snapshot == good)
        #expect(store.states[.claude]?.consecutiveFailures == 1)
    }

    @MainActor @Test func onSnapshotCalledOnSuccessOnly() {
        let store = UsageStore()
        var count = 0
        store.onSnapshot = { _ in count += 1 }
        store.record(.claude, .success(snap()), at: Date())
        store.record(.claude, .failure(.network("x")), at: Date())
        #expect(count == 1)
    }

    @MainActor @Test func pollerRecordsResults() async throws {
        let store = UsageStore()
        let fake = PollFakeProvider()
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 0.02 })
        poller.start()
        poller.start()
        let reached = try await waitUntil {
            (store.states[.claude]?.snapshot != nil) && ((store.states[.claude]?.consecutiveFailures ?? 0) >= 1)
        }
        poller.stop()
        #expect(reached)
        let state = try #require(store.states[.claude])
        #expect(state.snapshot != nil)
        #expect(state.consecutiveFailures >= 1)
        try await Task.sleep(for: .milliseconds(100))
        let after = fake.callCount
        try await Task.sleep(for: .milliseconds(200))
        #expect(fake.callCount == after)
    }

    @MainActor @Test func backoffArgsPassedThrough() async throws {
        let spy = PollIntervalSpy()
        let fake = PollScriptedProvider([.success(snap()), .failure(.network("x")), .failure(.rateLimited(retryAfter: 90))])
        let poller = ProviderPoller(providers: [fake], store: UsageStore(), intervalProvider: spy.record)
        poller.start()
        let reached = try await waitUntil { spy.calls.count >= 3 }
        poller.stop()
        #expect(reached)
        let calls = spy.calls
        #expect(calls.count >= 3)
        #expect(calls.prefix(3).map { $0.0 } == [0, 1, 2])
        #expect(calls.prefix(3).map { $0.1 } == [nil, nil, 90])
    }

    @MainActor @Test func localErrorsDoNotBackOff() async throws {
        let spy = PollIntervalSpy()
        let fake = PollScriptedProvider([.failure(.notRunning), .failure(.notRunning), .failure(.authExpired)])
        let store = UsageStore()
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: spy.record)
        poller.start()
        let reached = try await waitUntil {
            spy.calls.count >= 3 && (store.states[.claude]?.consecutiveFailures ?? 0) >= 3
        }
        poller.stop()
        #expect(reached)
        let calls = spy.calls
        #expect(calls.count >= 3)
        #expect(calls.allSatisfy { $0.0 == 0 && $0.1 == nil })
        #expect((store.states[.claude]?.consecutiveFailures ?? 0) >= 3)
    }

    @MainActor @Test func notSetUpDoesNotGrowBackoff() async throws {
        let spy = PollIntervalSpy()
        let fake = PollScriptedProvider([.failure(.network("offline")), .failure(.notSetUp),
                                         .failure(.notSetUp), .failure(.network("offline"))])
        let poller = ProviderPoller(providers: [fake], store: UsageStore(), intervalProvider: spy.record)
        poller.start()
        defer { poller.stop() }
        let reached = try await waitUntil { spy.calls.count >= 4 }
        #expect(reached)
        #expect(spy.calls.prefix(4).map { $0.0 } == [1, 0, 0, 1])
    }

    @MainActor @Test func localErrorsDoNotInflateLaterBackoff() async throws {
        let spy = PollIntervalSpy()
        let fake = PollScriptedProvider([.failure(.notRunning), .failure(.notRunning), .failure(.notRunning),
                                         .failure(.network("x"))])
        let poller = ProviderPoller(providers: [fake], store: UsageStore(), intervalProvider: spy.record)
        poller.start()
        let reached = try await waitUntil { spy.calls.count >= 4 }
        poller.stop()
        #expect(reached)
        let calls = spy.calls
        #expect(calls.count >= 4)
        // Failure count passed after each result: 0,0,0 for local errors, then 1 for the first network error.
        #expect(calls.prefix(4).map { $0.0 } == [0, 0, 0, 1])
    }

    @MainActor @Test func staleBumpsDisplay() async throws {
        let store = UsageStore()
        let t0 = Date()
        // lastSuccess so that lastSuccess + staleAfter + 1 lands ~0.5 s ahead.
        let last = t0.addingTimeInterval(-1.5)
        let fake = PollCountingProvider(.network("down"))
        store.record(.claude, .success(ProviderSnapshot(provider: .claude, planBadge: nil, limits: [],
                                                        fetchedAt: last, note: nil)), at: last)
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 600 }, staleAfter: 1)
        poller.start()
        try await Task.sleep(for: .milliseconds(2500))
        poller.stop()
        #expect(fake.callCount == 1)
        #expect(store.displayTick >= 1)
    }

    @MainActor @Test func sleepCappedAtUpcomingReset() async throws {
        let counter = PollResetProvider()
        // 600 s interval must stay far above waitUntil's 5 s timeout: only the reset cap can wake it in time.
        let poller = ProviderPoller(providers: [counter], store: UsageStore(), intervalProvider: { _, _, _ in 600 })
        poller.start()
        let reached = try await waitUntil { counter.callCount >= 2 }
        poller.stop()
        #expect(reached)
        #expect(counter.callCount >= 2)
    }

    @MainActor @Test func capSkippedWhenRateLimited() async throws {
        let store = UsageStore()
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: Date().addingTimeInterval(0.5))
        store.record(.claude, .success(ProviderSnapshot(provider: .claude, planBadge: nil, limits: [limit],
                                                        fetchedAt: Date(), note: nil)), at: Date())
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 600 })
        poller.start()
        try await Task.sleep(for: .milliseconds(2000))
        poller.stop()
        #expect(fake.callCount == 1)
    }

    @MainActor @Test func rateLimitedResetBumpsDisplayWithoutFetch() async throws {
        let store = UsageStore()
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: Date().addingTimeInterval(0.5))
        store.record(.claude, .success(ProviderSnapshot(provider: .claude, planBadge: nil, limits: [limit],
                                                        fetchedAt: Date(), note: nil)), at: Date())
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 600 })
        poller.start()
        // Reset is ~0.5 s out; wait for the display bump, then give a stray fetch time to show up.
        // retryAfter 300 s means a second fetch can only be a bug.
        let reached = try await waitUntil { store.displayTick >= 1 }
        try await Task.sleep(for: .milliseconds(300))
        poller.stop()
        #expect(reached)
        #expect(fake.callCount == 1)
    }
}

private final class PollCountingProvider: UsageProvider, @unchecked Sendable {
    let id: ProviderID = .claude
    private let lock = NSLock()
    private var calls = 0
    private let error: ProviderError
    init(_ error: ProviderError) { self.error = error }
    var callCount: Int { lock.withLock { calls } }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        lock.withLock { calls += 1 }
        throw error
    }
}

private final class PollResetProvider: UsageProvider, @unchecked Sendable {
    let id: ProviderID = .claude
    private let lock = NSLock()
    private var calls = 0
    var callCount: Int { lock.withLock { calls } }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        lock.withLock { calls += 1 }
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: now.addingTimeInterval(0.5))
        return ProviderSnapshot(provider: .claude, planBadge: nil, limits: [limit], fetchedAt: now, note: nil)
    }
}
