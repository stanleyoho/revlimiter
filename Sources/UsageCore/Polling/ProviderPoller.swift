import Foundation

@MainActor
public final class ProviderPoller {
    private let providers: [any UsageProvider]
    private let store: UsageStore
    private let intervalProvider: @Sendable (Int, TimeInterval?) -> TimeInterval
    private var tasks: [Task<Void, Never>] = []

    public init(providers: [any UsageProvider], store: UsageStore,
                intervalProvider: @escaping @Sendable (Int, TimeInterval?) -> TimeInterval = { BackoffPolicy.interval(afterFailures: $0, retryAfter: $1) }) {
        self.providers = providers
        self.store = store
        self.intervalProvider = intervalProvider
    }

    public func start() {
        guard tasks.isEmpty else { return }
        for provider in providers {
            tasks.append(Task { [store, intervalProvider] in
                while !Task.isCancelled {
                    let now = Date()
                    let result = await Task.detached { () -> Result<ProviderSnapshot, ProviderError> in
                        do throws(ProviderError) { return .success(try await provider.fetch(now: now)) }
                        catch { return .failure(error) }
                    }.value
                    if Task.isCancelled { return }
                    store.record(provider.id, result, at: now)
                    var retryAfter: TimeInterval?
                    var failures = store.states[provider.id]?.consecutiveFailures ?? 0
                    switch result {
                    case .failure(.rateLimited(let r)): retryAfter = r
                    // Local-only probes (no network load): keep polling at the base interval
                    // so the app recovers quickly once the user reopens the tool / refreshes login.
                    case .failure(.notRunning), .failure(.authExpired): failures = 0
                    default: break
                    }
                    var seconds = intervalProvider(failures, retryAfter)
                    // Wake just after the next reset so a passed reset is refetched promptly,
                    // even while backing off.
                    let after = Date()
                    let nextReset = store.states[provider.id]?.snapshot?.limits
                        .compactMap(\.resetsAt).filter { $0 > after }.min()
                    var rateLimited = false
                    if case .failure(.rateLimited) = result { rateLimited = true }  // honour Retry-After
                    if !rateLimited, let nextReset { seconds = min(seconds, max(1, nextReset.timeIntervalSince(after) + 1)) }
                    do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                }
            })
        }
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }
}
