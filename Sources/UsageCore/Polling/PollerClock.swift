import Foundation

struct PollerClock: Sendable {
    let now: @MainActor @Sendable () -> Date
    let sleep: @MainActor @Sendable (TimeInterval) async throws -> Void

    static let system = PollerClock(
        now: { Date() },
        sleep: { try await Task.sleep(for: .seconds($0)) }
    )
}
