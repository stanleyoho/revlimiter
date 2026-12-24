import Foundation

public struct MenuBarIconPolicy: Equatable {
    public let showMenuBarIcon: Bool
    public let showFloatingPill: Bool

    public init(showMenuBarIcon: Bool, showFloatingPill: Bool) {
        self.showMenuBarIcon = showMenuBarIcon
        self.showFloatingPill = showFloatingPill
    }

    public var isInserted: Bool {
        showMenuBarIcon || !showFloatingPill
    }

    public func removal(for inserted: Bool) -> Self? {
        guard inserted != isInserted, !inserted else { return nil }
        return Self(showMenuBarIcon: false, showFloatingPill: true)
    }

    public static func hasQuitReason(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass, event.eventID == kAEQuitApplication else {
            return false
        }
        return event.attributeDescriptor(forKeyword: kAEQuitReason) != nil
            || event.paramDescriptor(forKeyword: kAEQuitReason) != nil
    }

    public struct TerminationGuard {
        private var removedAt: TimeInterval?

        public init() {}

        public mutating func recordRemoval(at time: TimeInterval) {
            removedAt = time
        }

        public mutating func clear() {
            removedAt = nil
        }

        public mutating func shouldCancel(at time: TimeInterval, hasQuitReason: Bool) -> Bool {
            defer { clear() }
            guard !hasQuitReason, let removedAt else { return false }
            return (0...1).contains(time - removedAt)
        }
    }
}
