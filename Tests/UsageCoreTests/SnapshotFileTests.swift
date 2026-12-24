import Testing
import Foundation
@testable import UsageCore

private func tmpDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private func sample() -> [ProviderID: ProviderSnapshot] {
    let t = Date(timeIntervalSince1970: 1_700_000_000)
    return [
        .antigravity: ProviderSnapshot(provider: .antigravity, planBadge: nil, limits: [
            UsageLimit(id: "s", label: "5-hour", group: .session, percentUsed: 42, resetsAt: t.addingTimeInterval(3600), windowSeconds: 18000),
            UsageLimit(id: "m", label: "Gemini", group: .weekly, percentUsed: 10, resetsAt: nil, windowSeconds: 604800),
        ], fetchedAt: t, note: nil),
        .codex: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: t, note: "hi"),
    ]
}

// Version 1 fixture in rc.1's sorted-key write format.
private let releaseCandidateJSON = """
{
  "nextAttempts": {
    "antigravity": "2023-11-14T22:14:20Z",
    "claude": "2023-11-14T22:15:20Z",
    "codex": "2023-11-14T22:16:20Z"
  },
  "snapshots": [
    {
      "fetchedAt": "2023-11-14T22:13:20Z",
      "limits": [
        {"group":"weekly","id":"gemini_weekly","label":"Gemini Weekly","percentUsed":24,"resetsAt":"2023-11-14T23:13:20Z"}
      ],
      "provider": "antigravity"
    },
    {
      "fetchedAt": "2023-11-14T22:13:20Z",
      "limits": [
        {"group":"weekly","id":"opus","label":"Opus","model":"Opus","percentUsed":10}
      ],
      "planBadge": "Max",
      "provider": "claude"
    },
    {
      "fetchedAt": "2023-11-14T22:13:20Z",
      "limits": [],
      "note": "hi",
      "provider": "codex"
    }
  ],
  "version": 1
}
"""

@Suite struct SnapshotFileTests {
    @Test func defaultURLUsesRevlimiterFolder() {
        #expect(Array(SnapshotFile.defaultURL.pathComponents.suffix(2)) == ["Revlimiter", "snapshots.json"])
    }

    @Test func roundTrip() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("s.json")
        let file = SnapshotFile(url: url)
        try file.save(sample())
        #expect(file.load() == sample())
        let obj = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        #expect(obj?["version"] as? Int == 1)
    }

    @Test func legacyGemini() throws {
        let dir = tmpDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = SnapshotFile(url: dir.appendingPathComponent("snapshots.json"))
        var data = sample()
        let carbon = (1...5).map { UsageLimit(id: "Gemini Carbon|\($0)", label: "Carbon", group: .session,
                                             percentUsed: 0, resetsAt: nil) }
        data[.antigravity]?.limits = carbon
        data[.antigravity]?.planBadge = "PRO"
        try file.save(data)
        #expect(file.load() == [.codex: data[.codex]!])
        data[.antigravity]?.planBadge = nil
        try file.save(data)
        #expect(file.load()[.antigravity] == nil)
        data[.antigravity]?.limits = []
        data[.antigravity]?.planBadge = "PRO"
        try file.save(data)
        #expect(file.load()[.antigravity] == nil)
    }

    @Test func nextAttemptsRoundTrip() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = SnapshotFile(url: dir.appendingPathComponent("s.json"))
        let t = Date(timeIntervalSince1970: 1_700_000_500)
        try file.save(sample(), nextAttempts: [.codex: t, .antigravity: t.addingTimeInterval(60)])
        #expect(file.load() == sample())
        #expect(file.loadNextAttempts() == [.codex: t, .antigravity: t.addingTimeInterval(60)])
    }

    @Test func loadsVersion1FileWithoutNextAttempts() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("s.json")
        let json = #"{"version":1,"snapshots":[{"provider":"codex","planBadge":null,"limits":[],"fetchedAt":"2023-11-14T22:13:20Z","note":null}]}"#
        try Data(json.utf8).write(to: url)
        let file = SnapshotFile(url: url)
        #expect(file.load().count == 1)
        #expect(file.load()[.codex]?.fetchedAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(file.loadNextAttempts().isEmpty)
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

    @Test func loadValidatedThrowsForMissingFile() {
        let file = SnapshotFile(url: tmpDir().appendingPathComponent("s.json"))
        #expect(throws: CocoaError.self) { try file.loadValidated() }
    }

    @Test func loadValidatedThrowsForMalformedJSON() throws {
        try withSnapshotJSON("not json") { file, _ in
            #expect(throws: DecodingError.self) { try file.loadValidated() }
        }
    }

    @Test func loadValidatedThrowsForUnsupportedVersion() throws {
        try withSnapshotJSON(#"{"version":2,"snapshots":[]}"#) { file, _ in
            #expect(throws: (any Error).self) { try file.loadValidated() }
        }
    }

    @Test func loadValidatedAcceptsEmptySnapshots() throws {
        try withSnapshotJSON(#"{"version":1,"snapshots":[]}"#) { file, _ in
            let snapshots = try file.loadValidated()
            #expect(snapshots.isEmpty)
        }
    }

    @Test func loadsSupportedSnapshotsAndAttemptsFromReleaseCandidate() throws {
        try withSnapshotJSON(releaseCandidateJSON) { file, _ in
            let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000)
            #expect(file.load() == [
                .codex: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: fetchedAt, note: "hi"),
            ])
            #expect(file.loadNextAttempts() == [
                .antigravity: fetchedAt.addingTimeInterval(60), .codex: fetchedAt.addingTimeInterval(180),
            ])
        }
    }

    @Test func ignoresFileWithOnlyRetiredProvider() throws {
        let json = #"{"version":1,"snapshots":[{"provider":"claude","limits":[],"fetchedAt":"2023-11-14T22:13:20Z"}],"nextAttempts":{"claude":"2023-11-14T22:14:20Z"}}"#
        try withSnapshotJSON(json) { file, _ in
            #expect(file.load().isEmpty)
            #expect(file.loadNextAttempts().isEmpty)
        }
    }

    @Test(arguments: [
        #"{"provider":"cursor","limits":[],"fetchedAt":"2023-11-14T22:13:20Z"}"#,
        #"{"provider":"codex","limits":[]}"#,
        #"{"provider":3,"limits":[],"fetchedAt":"2023-11-14T22:13:20Z"}"#,
        #"{"provider":"codex","limits":[{"id":"w","label":"Weekly","group":"weekly","percentUsed":"x"}],"fetchedAt":"2023-11-14T22:13:20Z"}"#,
    ])
    func skipsInvalidElementAndKeepsOtherSnapshots(invalidElement: String) throws {
        let codex = #"{"provider":"codex","limits":[],"fetchedAt":"2023-11-14T22:13:20Z"}"#
        let gemini = #"{"provider":"antigravity","limits":[],"fetchedAt":"2023-11-14T22:13:20Z"}"#
        let json = """
        {"version":1,"snapshots":[\(codex),\(invalidElement),\(gemini)]}
        """
        try withSnapshotJSON(json) { file, _ in
            let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000)
            #expect(file.load() == [
                .codex: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: fetchedAt, note: nil),
                .antigravity: ProviderSnapshot(provider: .antigravity, planBadge: nil, limits: [],
                                               fetchedAt: fetchedAt, note: nil),
            ])
        }
    }

    @Test func rejectsNonArraySnapshots() throws {
        try withSnapshotJSON(#"{"version":1,"snapshots":{},"nextAttempts":{"codex":"2023-11-14T22:14:20Z"}}"#) { file, _ in
            #expect(file.load().isEmpty)
            #expect(file.loadNextAttempts().isEmpty)
        }
    }

    @Test func lastDuplicateProviderWins() throws {
        let json = """
        {"version":1,"snapshots":[
          {"provider":"codex","limits":[],"fetchedAt":"2023-11-14T22:13:20Z","note":"first"},
          {"provider":"codex","limits":[],"fetchedAt":"2023-11-14T22:14:20Z","note":"last"}
        ]}
        """
        try withSnapshotJSON(json) { file, _ in
            #expect(file.load() == [
                .codex: ProviderSnapshot(provider: .codex, planBadge: nil, limits: [],
                                         fetchedAt: Date(timeIntervalSince1970: 1_700_000_060), note: "last"),
            ])
        }
    }

    @Test func resavingReleaseCandidateDropsRetiredProvider() throws {
        try withSnapshotJSON(releaseCandidateJSON) { file, url in
            try file.save(file.load(), nextAttempts: file.loadNextAttempts())
            let written = String(decoding: try Data(contentsOf: url), as: UTF8.self)
            #expect(!written.contains(#""claude""#))
            #expect(Set(file.load().keys) == [.codex])
            #expect(Set(file.loadNextAttempts().keys) == [.codex, .antigravity])
        }
    }

    private func withSnapshotJSON(_ json: String, check: (SnapshotFile, URL) throws -> Void) throws {
        let dir = tmpDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("s.json")
        try Data(json.utf8).write(to: url)
        try check(SnapshotFile(url: url), url)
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
