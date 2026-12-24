import Foundation
import Observation

@MainActor @Observable
public final class UsageStore {
    public private(set) var states: [ProviderID: ProviderState] = [:]
    /// Bumped to make observers redraw time-derived values (e.g. a reset passing) without new data.
    public private(set) var displayTick: Int = 0
    @ObservationIgnored public var onSnapshot: ((ProviderSnapshot) -> Void)?
    /// Called after every scheduled attempt (success or failure) so callers can persist `nextAttemptAt`.
    @ObservationIgnored public var onScheduleNext: ((ProviderID) -> Void)?

    public init() {}

    public func remove(_ provider: ProviderID) { states.removeValue(forKey: provider) }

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
        onScheduleNext?(id)
    }

    /// Seeds saved next-attempt times (also for providers with no snapshot); does not call `onScheduleNext`.
    public func restoreNextAttempts(_ attempts: [ProviderID: Date]) {
        for (id, date) in attempts where id != .antigravity {
            var state = states[id] ?? ProviderState()
            if state.nextAttemptAt == nil { state.nextAttemptAt = date }
            states[id] = state
        }
    }

    /// Seeds providers that have no state yet from saved snapshots. Marked restored (stale) until a fetch succeeds; does not call `onSnapshot`.
    public func restore(_ snapshots: [ProviderID: ProviderSnapshot]) {
        for (id, snapshot) in snapshots where states[id] == nil {
            states[id] = ProviderState(snapshot: snapshot, lastSuccess: snapshot.fetchedAt, isRestored: true)
        }
    }
}
