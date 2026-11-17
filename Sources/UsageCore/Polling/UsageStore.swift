import Foundation
import Observation

@MainActor @Observable
public final class UsageStore {
    public private(set) var states: [ProviderID: ProviderState] = [:]
    @ObservationIgnored public var onSnapshot: ((ProviderSnapshot) -> Void)?

    public init() {}

    public func record(_ id: ProviderID, _ result: Result<ProviderSnapshot, ProviderError>, at: Date) {
        var state = states[id] ?? ProviderState()
        state.apply(result, at: at)
        states[id] = state
        if case .success(let snapshot) = result { onSnapshot?(snapshot) }
    }
}
