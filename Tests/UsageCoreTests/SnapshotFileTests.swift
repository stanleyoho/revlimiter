import Testing
import Foundation
@testable import UsageCore

private func tmpDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private func sample() -> [ProviderID: ProviderSnapshot] {
    let t = Date(timeIntervalSince1970: 1_700_000_000)
    return [
        .claude: ProviderSnapshot(provider: .claude, planBadge: "Max", limits: [
            UsageLimit(id: "s", label: "5 小時", group: .session, percentUsed: 42, resetsAt: t.addingTimeInterval(3600)),
            UsageLimit(id: "m", label: "Opus", group: .weekly, percentUsed: 10, resetsAt: nil, model: "Opus"),
        ], fetchedAt: t, note: nil),
        .codex: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: t, note: "hi"),
    ]
}

@Suite struct SnapshotFileTests {
    @Test func roundTrip() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("s.json")
        let file = SnapshotFile(url: url)
        try file.save(sample())
        #expect(file.load() == sample())
        let obj = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        #expect(obj?["version"] as? Int == 1)
    }

    @Test func loadIgnoresGarbageAndWrongVersion() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("s.json")
        let file = SnapshotFile(url: url)
        #expect(file.load().isEmpty)
        try Data("not json".utf8).write(to: url)
        #expect(file.load().isEmpty)
        try file.save(sample())
        let valid = try Data(contentsOf: url)
        try valid.prefix(valid.count / 2).write(to: url)
        #expect(file.load().isEmpty)
        try Data(#"{"version":2,"snapshots":[]}"#.utf8).write(to: url)
        #expect(file.load().isEmpty)
    }

    @Test func saveCreatesDirectory() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("a/b/snapshots.json")
        try SnapshotFile(url: url).save(sample())
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func savedJSONHasNoCredentialKeys() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("s.json")
        try SnapshotFile(url: url).save(sample())
        let text = String(decoding: try Data(contentsOf: url), as: UTF8.self).lowercased()
        for word in ["token", "secret", "password", "authorization"] {
            #expect(!text.contains(word))
        }
    }
}
