import Foundation

@MainActor
public final class ProviderPoller {
    private let providers: [any UsageProvider]
    private let store: UsageStore
    private let intervalProvider: @Sendable (ProviderID, Int, TimeInterval?) -> TimeInterval
    private let staleAfter: TimeInterval
    private var tasks: [Task<Void, Never>] = []

    public init(providers: [any UsageProvider], store: UsageStore,
                intervalProvider: @escaping @Sendable (ProviderID, Int, TimeInterval?) -> TimeInterval = {
                    BackoffPolicy.interval(afterFailures: $1, retryAfter: $2, base: BackoffPolicy.baseInterval(for: $0))
                },
                staleAfter: TimeInterval = 120) {
        self.staleAfter = staleAfter
        self.providers = providers
        self.store = store
        self.intervalProvider = intervalProvider
    }

    /// Wait before the first fetch so a restart does not fetch earlier than one interval after the last success.
    public nonisolated static func initialDelay(lastSuccess: Date?, interval: TimeInterval, now: Date) -> TimeInterval {
        guard let lastSuccess else { return 0 }
        return min(interval, max(0, interval - now.timeIntervalSince(lastSuccess)))
    }

    public func start() {
        guard tasks.isEmpty else { return }
        for provider in providers {
            tasks.append(Task { [store, intervalProvider, staleAfter] in
                // Consecutive failures that count toward backoff: local-only ones (notRunning, and
                // authExpired which also covers HTTP 401/403) never grow it, so the first later
                // network error does not jump straight to a long backoff.
                var backoffFailures = 0
                // Only restored (from disk) data defers the first fetch; otherwise fetch immediately.
                if let state = store.states[provider.id], state.isRestored {
                    let delay = Self.initialDelay(lastSuccess: state.lastSuccess,
                                                  interval: intervalProvider(provider.id, 0, nil), now: Date())
                    if delay > 0 {
                        store.scheduleNext(provider.id, at: Date().addingTimeInterval(delay))
                        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    }
                }
                while !Task.isCancelled {
                    let now = Date()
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
                    // Local-only probes (no network load): keep polling at the base interval
                    // so the app recovers quickly once the user reopens the tool / refreshes login.
                    case .failure(.notRunning), .failure(.authExpired): backoffFailures = 0
                    case .failure(.rateLimited(let r)): retryAfter = r; rateLimited = true; backoffFailures += 1
                    case .failure: backoffFailures += 1
                    }
                    let seconds = intervalProvider(provider.id, backoffFailures, retryAfter)
                    let after = Date()
                    store.scheduleNext(provider.id, at: after.addingTimeInterval(seconds))
                    let state = store.states[provider.id]
                    let nextReset = state?.snapshot?.limits
                        .compactMap(\.resetsAt).filter { $0 > after }.min()
                    let untilReset = nextReset.map { max(1, $0.timeIntervalSince(after) + 1) }.flatMap { $0 < seconds ? $0 : nil }
                    // Redraw (no fetch) when the last good data turns stale, so the menu bar can dim it.
                    let untilStale = state?.lastSuccess
                        .map { $0.timeIntervalSince(after) + staleAfter + 1 }
                        .flatMap { $0 > 0 && $0 < seconds ? $0 : nil }
                    do {
                        var slept: TimeInterval = 0
                        var pendingReset = untilReset
                        var pendingStale = untilStale
                        while true {
                            let wake = min(pendingReset ?? .infinity, pendingStale ?? .infinity)
                            if wake >= seconds {
                                try await Task.sleep(for: .seconds(seconds - slept))
                                break
                            }
                            try await Task.sleep(for: .seconds(wake - slept))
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
