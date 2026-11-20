import Foundation
import Observation

@MainActor @Observable
public final class UsageStore {
    public private(set) var states: [ProviderID: ProviderState] = [:]
    /// Bumped to make observers redraw time-derived values (e.g. a reset passing) without new data.
    public private(set) var displayTick: Int = 0
    @ObservationIgnored public var onSnapshot: ((ProviderSnapshot) -> Void)?

    public init() {}

    public func bumpDisplay() { displayTick += 1 }

    public func record(_ id: ProviderID, _ result: Result<ProviderSnapshot, ProviderError>, at: Date) {
        var state = states[id] ?? ProviderState()
        state.apply(result, at: at)
        states[id] = state
        if case .success(let snapshot) = result { onSnapshot?(snapshot) }
    }

    public func scheduleNext(_ id: ProviderID, at: Date) {
        var state = states[id] ?? ProviderState()
        state.nextAttemptAt = at
        states[id] = state
    }

    /// Seeds providers that have no state yet from saved snapshots. Marked restored (stale) until a fetch succeeds; does not call `onSnapshot`.
    public func restore(_ snapshots: [ProviderID: ProviderSnapshot]) {
        for (id, snapshot) in snapshots where states[id] == nil {
            states[id] = ProviderState(snapshot: snapshot, lastSuccess: snapshot.fetchedAt, isRestored: true)
        }
    }
}
