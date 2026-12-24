import Testing
import Foundation
@testable import UsageCore

private func snap(_ at: Date = Date(timeIntervalSince1970: 1000)) -> ProviderSnapshot {
    ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: at, note: nil)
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
    let id: ProviderID = .codex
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
    let id: ProviderID = .codex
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

    @Test func backoffWithCustomBase() {
        let got = (0...4).map { BackoffPolicy.interval(afterFailures: $0, retryAfter: nil, base: 60) }
        #expect(got == [60, 120, 240, 480, 600])
    }

    @Test func baseIntervals() {
        #expect(BackoffPolicy.baseInterval(for: .codex) == 30)
        #expect(BackoffPolicy.baseInterval(for: .antigravity) == 300)
        for provider in [ProviderID.codex, .antigravity] {
            let intervals = (0...5).map {
                BackoffPolicy.interval(afterFailures: $0, retryAfter: nil,
                                       base: BackoffPolicy.baseInterval(for: provider),
                                       retryBase: BackoffPolicy.retryBase(for: provider))
            }
            #expect(intervals == [provider == .antigravity ? 300 : 30, 60, 120, 240, 480, 600])
        }
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: nil, base: 300) == 600)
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
        store.restore([.codex: snap(Date())])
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
        store.restore([.codex: snap(Date())])
        let fake = PollCountingProvider(.network("down"))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 1.0 })
        let startedAt = Date()
        poller.start()
        try await Task.sleep(for: .milliseconds(30))
        let next = try #require(store.states[.codex]?.nextAttemptAt)
        #expect(abs(next.timeIntervalSince(startedAt) - 1.0) < 0.1)
        try await Task.sleep(for: .milliseconds(70))
        // Absence check at ~100 ms; fetch is due at ~1.0 s (~900 ms margin).
        #expect(fake.callCount == 0)
        // Positive wait: 5 s default timeout is far above the 1.0 s delay.
        let reached = try await waitUntil { fake.callCount >= 1 }
        poller.stop()
        #expect(reached)
        // A failed first fetch must not clear the restored (stale) marker.
        #expect(store.states[.codex]?.isRestored == true)
    }

    @MainActor @Test func restartRespectsSavedNextAttempt() async throws {
        let store = UsageStore()
        store.restore([.codex: snap(Date(timeIntervalSinceNow: -3600))])
        store.restoreNextAttempts([.codex: Date(timeIntervalSinceNow: 1.0)])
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
        store.restoreNextAttempts([.codex: Date(timeIntervalSinceNow: 1.0)])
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
        store.record(.codex, .failure(.network("down")), at: Date())
        store.scheduleNext(.codex, at: Date().addingTimeInterval(5))
        #expect(fired == [.codex])
        #expect(store.states[.codex]?.nextAttemptAt != nil)
    }

    @MainActor @Test func nextAttemptRecorded() async throws {
        let store = UsageStore()
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, r in r ?? 0.02 })
        poller.start()
        var resultTime: Date?
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(20))
            if store.states[.codex]?.lastError != nil { resultTime = Date(); break }
        }
        poller.stop()
        let t = try #require(resultTime)
        let next = try #require(store.states[.codex]?.nextAttemptAt)
        #expect(abs(next.timeIntervalSince(t) - 300) < 2)
    }

    @Test func retryAfterRespected() {
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 300) == 300)
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 5000) == 600)
    }

    @MainActor @Test func restoredStateIsStaleUntilSuccess() {
        let store = UsageStore()
        store.restore([.codex: snap(Date())])
        #expect(store.states[.codex]!.isStale(now: Date()))
        store.record(.codex, .success(snap(Date())), at: Date())
        #expect(!store.states[.codex]!.isStale(now: Date()))
    }

    @MainActor @Test func restoreDoesNotCallOnSnapshot() {
        let store = UsageStore()
        var count = 0
        store.onSnapshot = { _ in count += 1 }
        store.restore([.codex: snap()])
        #expect(count == 0)
    }

    @MainActor @Test func restoreSkipsProvidersWithState() {
        let store = UsageStore()
        let fresh = snap(Date(timeIntervalSince1970: 2000))
        store.record(.codex, .success(fresh), at: Date(timeIntervalSince1970: 2000))
        store.restore([.codex: snap(Date(timeIntervalSince1970: 1000))])
        #expect(store.states[.codex]?.snapshot == fresh)
        #expect(store.states[.codex]?.isRestored == false)
    }

    @MainActor @Test func storeKeepsLastGoodOnFailure() {
        let store = UsageStore()
        let good = snap()
        store.record(.codex, .success(good), at: Date(timeIntervalSince1970: 1000))
        store.record(.codex, .failure(.network("x")), at: Date(timeIntervalSince1970: 1030))
        #expect(store.states[.codex]?.snapshot == good)
        #expect(store.states[.codex]?.consecutiveFailures == 1)
    }

    @MainActor @Test func onSnapshotCalledOnSuccessOnly() {
        let store = UsageStore()
        var count = 0
        store.onSnapshot = { _ in count += 1 }
        store.record(.codex, .success(snap()), at: Date())
        store.record(.codex, .failure(.network("x")), at: Date())
        #expect(count == 1)
    }

    @MainActor @Test func pollerRecordsResults() async throws {
        let store = UsageStore()
        let fake = PollFakeProvider()
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 0.02 })
        poller.start()
        poller.start()
        let reached = try await waitUntil {
            (store.states[.codex]?.snapshot != nil) && ((store.states[.codex]?.consecutiveFailures ?? 0) >= 1)
        }
        poller.stop()
        #expect(reached)
        let state = try #require(store.states[.codex])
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
        let fake = PollScriptedProvider([.failure(.outdatedTool), .failure(.outdatedTool), .failure(.authExpired)])
        let store = UsageStore()
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: spy.record)
        poller.start()
        let reached = try await waitUntil {
            spy.calls.count >= 3 && (store.states[.codex]?.consecutiveFailures ?? 0) >= 3
        }
        poller.stop()
        #expect(reached)
        let calls = spy.calls
        #expect(calls.count >= 3)
        #expect(calls.allSatisfy { $0.0 == 0 && $0.1 == nil })
        #expect((store.states[.codex]?.consecutiveFailures ?? 0) >= 3)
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
        let fake = PollScriptedProvider([.failure(.outdatedTool), .failure(.outdatedTool), .failure(.outdatedTool),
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
        let clock = PollTestClock()
        let t0 = clock.now
        // lastSuccess so that lastSuccess + staleAfter + 1 lands ~0.5 s ahead.
        let last = t0.addingTimeInterval(-1.5)
        let fake = PollCountingProvider(.network("down"))
        store.record(.codex, .success(ProviderSnapshot(provider: .codex, planBadge: nil, limits: [],
                                                        fetchedAt: last, note: nil)), at: last)
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, _ in 600 },
                                    staleAfter: 1, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let firstWake = t0.addingTimeInterval(0.5)
        let sleeping = try await waitUntil { clock.nextWake == firstWake }
        try #require(sleeping)
        clock.advance(by: 0.25)
        #expect(clock.nextWake == firstWake)
        #expect(store.displayTick == 0)
        clock.advance(by: 0.5)
        let reached = try await waitUntil {
            store.displayTick >= 1 && clock.nextWake == t0.addingTimeInterval(600.25)
        }
        #expect(reached)
        #expect(fake.callCount == 1)
    }

    @MainActor @Test func sleepCappedAtUpcomingReset() async throws {
        let clock = PollTestClock()
        let t0 = clock.now
        let counter = PollResetProvider()
        // 600 s interval must stay far above waitUntil's 5 s timeout: only the reset cap can wake it in time.
        let poller = ProviderPoller(providers: [counter], store: UsageStore(), intervalProvider: { _, _, _ in 600 },
                                    staleAfter: 120, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let firstWake = t0.addingTimeInterval(1.5)
        let sleeping = try await waitUntil { clock.nextWake == firstWake }
        try #require(sleeping)
        clock.advance(by: 1)
        #expect(clock.nextWake == firstWake)
        #expect(counter.callCount == 1)
        clock.advance(by: 1)
        let reached = try await waitUntil { counter.callCount >= 2 }
        #expect(reached)
        #expect(counter.callCount >= 2)
    }

    @MainActor @Test func capSkippedWhenRateLimited() async throws {
        let store = UsageStore()
        let clock = PollTestClock()
        let t0 = clock.now
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: t0.addingTimeInterval(0.5))
        store.record(.codex, .success(ProviderSnapshot(provider: .codex, planBadge: nil, limits: [limit],
                                                        fetchedAt: t0, note: nil)), at: t0)
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, retryAfter in retryAfter ?? 600 },
                                    staleAfter: 600, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let firstWake = t0.addingTimeInterval(1.5)
        let sleeping = try await waitUntil { clock.nextWake == firstWake }
        try #require(sleeping)
        clock.advance(by: 1)
        #expect(clock.nextWake == firstWake)
        #expect(fake.callCount == 1)
        clock.advance(by: 1)
        let waitingToRetry = try await waitUntil { clock.nextWake == t0.addingTimeInterval(300.5) }
        try #require(waitingToRetry)
        #expect(fake.callCount == 1)
        poller.stop()
        let cancelled = try await waitUntil { clock.nextWake == nil }
        #expect(cancelled)
        #expect(fake.callCount == 1)
    }

    @MainActor @Test func rateLimitedResetBumpsDisplayWithoutFetch() async throws {
        let store = UsageStore()
        let clock = PollTestClock()
        let t0 = clock.now
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: t0.addingTimeInterval(0.5))
        store.record(.codex, .success(ProviderSnapshot(provider: .codex, planBadge: nil, limits: [limit],
                                                        fetchedAt: t0, note: nil)), at: t0)
        let fake = PollCountingProvider(.rateLimited(retryAfter: 300))
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _, retryAfter in retryAfter ?? 600 },
                                    staleAfter: 600, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let firstWake = t0.addingTimeInterval(1.5)
        let sleeping = try await waitUntil { clock.nextWake == firstWake }
        try #require(sleeping)
        // Reset is ~0.5 s out; wait for the display bump, then give a stray fetch time to show up.
        // retryAfter 300 s means a second fetch can only be a bug.
        clock.advance(by: 0.25)
        #expect(clock.nextWake == firstWake)
        #expect(store.displayTick == 0)
        clock.advance(by: 1.5)
        let reached = try await waitUntil { store.displayTick >= 1 && clock.nextWake == t0.addingTimeInterval(300.25) }
        #expect(reached)
        #expect(fake.callCount == 1)
    }

    @MainActor @Test func coincidentStaleAndResetWakeRedrawsThenFetches() async throws {
        let clock = PollTestClock()
        let t0 = clock.now
        let store = UsageStore()
        let counter = PollResetProvider()
        let poller = ProviderPoller(providers: [counter], store: store, intervalProvider: { _, _, _ in 600 },
                                    staleAfter: 0.5, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let sleeping = try await waitUntil { clock.nextWake == t0.addingTimeInterval(1.5) }
        try #require(sleeping)
        clock.advance(by: 2)
        let reached = try await waitUntil { store.states[.codex]?.lastSuccess == clock.now }
        try #require(reached)
        #expect(store.displayTick == 1)
        #expect(counter.callCount == 2)
    }

    @MainActor @Test func distinctStaleAndResetWakesRedrawInOrder() async throws {
        let clock = PollTestClock()
        let t0 = clock.now
        let staleWake = t0.addingTimeInterval(1)
        let resetWake = t0.addingTimeInterval(1.5)
        let store = UsageStore()
        let counter = PollResetProvider()
        let poller = ProviderPoller(providers: [counter], store: store, intervalProvider: { _, _, _ in 600 },
                                    staleAfter: 0, clock: clock.source)
        poller.start()
        defer { poller.stop() }
        let sleeping = try await waitUntil { clock.nextWake == staleWake }
        try #require(sleeping)

        var displayTicks: [Int] = []
        try await clock.advance(by: 2) { wake in
            if wake == staleWake {
                let waitingForReset = try await waitUntil { clock.nextWake == resetWake }
                try #require(waitingForReset)
                #expect(counter.callCount == 1)
            } else {
                try #require(wake == resetWake)
                let fetched = try await waitUntil { store.states[.codex]?.lastSuccess == resetWake }
                try #require(fetched)
                #expect(counter.callCount == 2)
            }
            displayTicks.append(store.displayTick)
        }
        #expect(displayTicks == [1, 2])
    }
}

private final class PollCountingProvider: UsageProvider, @unchecked Sendable {
    let id: ProviderID = .codex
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
    let id: ProviderID = .codex
    private let lock = NSLock()
    private var calls = 0
    var callCount: Int { lock.withLock { calls } }
    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        lock.withLock { calls += 1 }
        let limit = UsageLimit(id: "s", label: "s", group: .session, percentUsed: 90,
                               resetsAt: now.addingTimeInterval(0.5))
        return ProviderSnapshot(provider: .codex, planBadge: nil, limits: [limit], fetchedAt: now, note: nil)
    }
}

@MainActor
private final class PollTestClock {
    private struct Sleeper {
        let deadline: Date
        let continuation: CheckedContinuation<Void, any Error>
    }

    private(set) var now = Date(timeIntervalSince1970: 1_800_000_000)
    private var sleepers: [UUID: Sleeper] = [:]

    var source: PollerClock {
        PollerClock(now: { self.now }, sleep: { try await self.sleep($0) })
    }

    var nextWake: Date? { sleepers.values.map(\.deadline).min() }

    func advance(by seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        let ready = sleepers.filter { $0.value.deadline <= now }
        for (id, sleeper) in ready {
            sleepers.removeValue(forKey: id)
            sleeper.continuation.resume()
        }
    }

    func advance(by seconds: TimeInterval, afterWake: (Date) async throws -> Void) async rethrows {
        let target = now.addingTimeInterval(seconds)
        while let wake = nextWake, wake <= target {
            advance(by: wake.timeIntervalSince(now))
            try await afterWake(wake)
        }
        advance(by: target.timeIntervalSince(now))
    }

    private func sleep(_ seconds: TimeInterval) async throws {
        try Task.checkCancellation()
        guard seconds > 0 else { return }
        let id = UUID()
        let deadline = now.addingTimeInterval(seconds)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
            }
        } onCancel: {
            Task { @MainActor in
                self.sleepers.removeValue(forKey: id)?.continuation.resume(throwing: CancellationError())
            }
        }
        try Task.checkCancellation()
    }
}
