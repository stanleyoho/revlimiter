import Foundation

@MainActor
public final class ProviderPoller {
    private let providers: [any UsageProvider]
    private let store: UsageStore
    private let intervalProvider: @Sendable (ProviderID, Int, TimeInterval?) -> TimeInterval
    private let staleAfter: TimeInterval?
    private let clock: PollerClock
    private var tasks: [Task<Void, Never>] = []

    public convenience init(providers: [any UsageProvider], store: UsageStore,
                            intervalProvider: @escaping @Sendable (ProviderID, Int, TimeInterval?) -> TimeInterval = {
                                BackoffPolicy.interval(afterFailures: $1, retryAfter: $2, base: BackoffPolicy.baseInterval(for: $0),
                                                       retryBase: BackoffPolicy.retryBase(for: $0))
                            },
                            staleAfter: TimeInterval? = nil) {
        self.init(providers: providers, store: store, intervalProvider: intervalProvider, staleAfter: staleAfter, clock: .system)
    }

    init(providers: [any UsageProvider], store: UsageStore,
         intervalProvider: @escaping @Sendable (ProviderID, Int, TimeInterval?) -> TimeInterval,
         staleAfter: TimeInterval?, clock: PollerClock) {
        self.staleAfter = staleAfter
        self.providers = providers
        self.store = store
        self.intervalProvider = intervalProvider
        self.clock = clock
    }

    /// Wait before the first fetch so a restart does not fetch earlier than one interval after the last success.
    public nonisolated static func initialDelay(lastSuccess: Date?, interval: TimeInterval, now: Date) -> TimeInterval {
        guard let lastSuccess else { return 0 }
        return min(interval, max(0, interval - now.timeIntervalSince(lastSuccess)))
    }

    /// Delay before a provider's first fetch: the later of the restored-interval rule and any saved next
    /// attempt, clamped to [0, 600] s so a clock moved back never stalls polling.
    public nonisolated static func firstFetchDelay(state: ProviderState?, interval: TimeInterval, now: Date) -> TimeInterval {
        guard let state else { return 0 }
        let restored = state.isRestored ? initialDelay(lastSuccess: state.lastSuccess, interval: interval, now: now) : 0
        let saved = state.nextAttemptAt.map { $0.timeIntervalSince(now) } ?? 0
        return min(600, max(0, restored, saved))
    }

    public func start() {
        guard tasks.isEmpty else { return }
        for provider in providers {
            tasks.append(Task { [store, intervalProvider, staleAfter, clock] in
                // Setup, sign-in and tool availability errors keep the base polling interval.
                var backoffFailures = 0
                // Restored data and a saved next attempt defer the first fetch; otherwise fetch immediately.
                let startNow = clock.now()
                let initial = store.states[provider.id]
                // Only ask for the interval when a restored snapshot needs it (keeps interval calls unchanged otherwise).
                let delay = Self.firstFetchDelay(state: initial,
                                                 interval: initial?.isRestored == true ? intervalProvider(provider.id, 0, nil) : 0,
                                                 now: startNow)
                if delay > 0 {
                    store.scheduleNext(provider.id, at: startNow.addingTimeInterval(delay))
                    do { try await clock.sleep(delay) } catch { return }
                }
                while !Task.isCancelled {
                    let now = clock.now()
                    let result = await Task.detached { () -> Result<ProviderSnapshot, ProviderError> in
                        do throws(ProviderError) { return .success(try await provider.fetch(now: now)) }
                        catch { return .failure(error) }
                    }.value
                    if Task.isCancelled { return }
                    store.record(provider.id, result, at: now)
                    var retryAfter: TimeInterval?
                    var rateLimited = false
                    switch result {
                    case .success: backoffFailures = 0
                    case .failure(.outdatedTool), .failure(.notSetUp), .failure(.authExpired):
                        backoffFailures = 0
                    case .failure(.rateLimited(let r)): retryAfter = r; rateLimited = true; backoffFailures += 1
                    case .failure: backoffFailures += 1
                    }
                    let seconds = intervalProvider(provider.id, backoffFailures, retryAfter)
                    let after = clock.now()
                    store.scheduleNext(provider.id, at: after.addingTimeInterval(seconds))
                    let state = store.states[provider.id]
                    let nextReset = state?.snapshot?.limits
                        .compactMap(\.resetsAt).filter { $0 > after }.min()
                    let untilReset = nextReset.map { max(1, $0.timeIntervalSince(after) + 1) }.flatMap { $0 < seconds ? $0 : nil }
                    // Redraw (no fetch) when the last good data turns stale, so the menu bar can dim it.
                    let untilStale = state?.lastSuccess
                        .map { $0.timeIntervalSince(after) + (staleAfter ?? ProviderSnapshot.staleAfter(for: provider.id)) + 1 }
                        .flatMap { $0 > 0 && $0 < seconds ? $0 : nil }
                    do {
                        var slept: TimeInterval = 0
                        var pendingReset = untilReset
                        var pendingStale = untilStale
                        while true {
                            let wake = min(pendingReset ?? .infinity, pendingStale ?? .infinity)
                            if wake >= seconds {
                                try await clock.sleep(seconds - slept)
                                break
                            }
                            try await clock.sleep(wake - slept)
                            slept = wake
                            store.bumpDisplay()
                            // A passed reset triggers a fetch, except while Retry-After still governs.
                            if pendingReset == wake && !rateLimited { break }
                            if pendingReset == wake { pendingReset = nil }
                            if pendingStale == wake { pendingStale = nil }
                        }
                    } catch { return }
                }
            })
        }
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }
}
