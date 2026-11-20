import Foundation

/// On-disk copy of the last good snapshots. Holds usage numbers only, never credentials.
public struct SnapshotFile: Sendable {
    private struct Payload: Codable {
        var version: Int
        var snapshots: [ProviderSnapshot]
    }

    private static let currentVersion = 1
    private let url: URL

    public init(url: URL) { self.url = url }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AIUsageBar", isDirectory: true)
            .appendingPathComponent("snapshots.json")
    }

    /// Returns [:] when the file is missing, unreadable or has another version.
    public func load() -> [ProviderID: ProviderSnapshot] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(Payload.self, from: data),
              payload.version == Self.currentVersion else { return [:] }
        return Dictionary(payload.snapshots.map { ($0.provider, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func save(_ snapshots: [ProviderID: ProviderSnapshot]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let ordered = snapshots.values.sorted { $0.provider.rawValue < $1.provider.rawValue }
        let data = try encoder.encode(Payload(version: Self.currentVersion, snapshots: ordered))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
