import Foundation

/// On-disk copy of the last good snapshots. Holds usage numbers only, never credentials.
public struct SnapshotFile: Sendable {
    private struct Payload: Codable {
        var version: Int
        var snapshots: [ProviderSnapshot]
        /// Optional: files written before this field existed still load. Keyed by ProviderID raw value.
        var nextAttempts: [String: Date]?

        private enum CodingKeys: String, CodingKey { case version, snapshots, nextAttempts }

        init(version: Int, snapshots: [ProviderSnapshot], nextAttempts: [String: Date]?) {
            self.version = version
            self.snapshots = snapshots
            self.nextAttempts = nextAttempts
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            version = try container.decode(Int.self, forKey: .version)
            nextAttempts = try container.decodeIfPresent([String: Date].self, forKey: .nextAttempts)
            var elements = try container.nestedUnkeyedContainer(forKey: .snapshots)
            snapshots = []
            while !elements.isAtEnd {
                // Take the next element before decoding so a retired provider or malformed row cannot block the rest.
                let element = try elements.superDecoder()
                if let snapshot = try? ProviderSnapshot(from: element) {
                    if snapshot.provider == .antigravity,
                       snapshot.planBadge != nil || snapshot.limits.contains(where: { $0.windowSeconds == nil }) {
                        continue
                    }
                    snapshots.append(snapshot)
                }
            }
        }
    }

    private static let currentVersion = 1
    private enum LoadError: Error { case unsupportedVersion }
    private let url: URL

    public init(url: URL) { self.url = url }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.name, isDirectory: true)
            .appendingPathComponent("snapshots.json")
    }

    private func loadPayload() throws -> Payload {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(Payload.self, from: data)
        guard payload.version == Self.currentVersion else { throw LoadError.unsupportedVersion }
        return payload
    }

    /// Returns [:] when the file is missing, unreadable or has another version.
    public func load() -> [ProviderID: ProviderSnapshot] {
        (try? loadValidated().filter { $0.key != .claude }) ?? [:]
    }

    public func loadValidated() throws -> [ProviderID: ProviderSnapshot] {
        let payload = try loadPayload()
        return Dictionary(payload.snapshots.map { ($0.provider, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// Saved next-attempt times; [:] when absent, unreadable, wrong version, or with unknown provider keys.
    public func loadNextAttempts() -> [ProviderID: Date] {
        guard let raw = try? loadPayload().nextAttempts else { return [:] }
        var result: [ProviderID: Date] = [:]
        for (key, date) in raw { if let id = ProviderID(rawValue: key), id != .claude { result[id] = date } }
        return result
    }

    public func save(_ snapshots: [ProviderID: ProviderSnapshot], nextAttempts: [ProviderID: Date] = [:]) throws {
        let nextAttempts = nextAttempts.filter { $0.key != .claude }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let ordered = snapshots.values.filter { $0.provider != .claude }.sorted { $0.provider.rawValue < $1.provider.rawValue }
        let data = try encoder.encode(Payload(
            version: Self.currentVersion, snapshots: ordered,
            nextAttempts: nextAttempts.isEmpty ? nil : Dictionary(uniqueKeysWithValues: nextAttempts.map { ($0.key.rawValue, $0.value) })))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
