import Testing
import Foundation
@testable import UsageCore

private func snap(_ at: Date = Date(timeIntervalSince1970: 1000)) -> ProviderSnapshot {
    ProviderSnapshot(provider: .claude, planBadge: nil, limits: [], fetchedAt: at, note: nil)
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

@Suite struct PollingTests {
    @Test func backoffSequence() {
        let got = (0...5).map { BackoffPolicy.interval(afterFailures: $0, retryAfter: nil) }
        #expect(got == [30, 60, 120, 240, 480, 600])
    }

    @Test func retryAfterRespected() {
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 300) == 300)
        #expect(BackoffPolicy.interval(afterFailures: 1, retryAfter: 5000) == 600)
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
        let poller = ProviderPoller(providers: [fake], store: store, intervalProvider: { _, _ in 0.02 })
        poller.start()
        poller.start()
        try await Task.sleep(for: .milliseconds(400))
        poller.stop()
        let state = try #require(store.states[.claude])
        #expect(state.snapshot != nil)
        #expect(state.consecutiveFailures >= 1)
        try await Task.sleep(for: .milliseconds(100))
        let after = fake.callCount
        try await Task.sleep(for: .milliseconds(200))
        #expect(fake.callCount == after)
    }
}
