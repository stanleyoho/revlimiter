import Foundation
import Testing
@testable import UsageCore

private let sampleUsage = #"{"conversation_id":"","status":"SUCCESS","response":"…","command":{"name":"usage","data":{"description":"…","groups":[{"name":"Gemini Models","description":"…","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","description":"…","window":"weekly","remaining_fraction":0.2759783864021301,"reset_time":"2026-12-27T15:41:49Z"},{"id":"gemini-5h","name":"Five Hour Limit Remaining","description":"…","window":"5h","remaining_fraction":0.6944429874420166,"reset_time":"2026-12-24T17:01:00Z"}]},{"name":"Claude and GPT models","description":"…","buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1},{"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1}]}]}}}"#

private struct StubRunner: CommandRunner {
    var versionError: CommandError?
    var version = "1.6.4"
    var error: CommandError?
    var path = "/bin/sh"

    func run(_ executable: String, _ arguments: [String], environment: [String: String], directory: URL?) throws -> Data {
        #expect(executable == path)
        #expect(environment["AGY_CLI_DISABLE_AUTO_UPDATE"] == "true")
        #expect(directory?.path == "/")
        if arguments == ["--version"] {
            if let versionError { throw versionError }
            return Data(version.utf8)
        }
        #expect(versionError == nil)
        #expect(arguments == ["--log-file", "/dev/null", "usage", "--json"])
        if let error { throw error }
        return Data(sampleUsage.utf8)
    }
}

@Suite struct AntigravityTests {
    let now = Date(timeIntervalSince1970: 1700000000)

    func parse(_ json: String) throws(ProviderError) -> ProviderSnapshot {
        try AgyUsageParser.parse(Data(json.utf8), now: now)
    }

    func wrap(_ rows: String) -> String {
        #"{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[\#(rows)]}]}}}"#
    }

    func row(_ fields: String) -> String {
        #"{"id":"gemini-a","window":"5h",\#(fields)}"#
    }

    @Test func antigravityCardTitle() {
        #expect(ProviderID.antigravity.displayName == "Gemini (Antigravity)")
    }

    @Test func realUsage() throws {
        let result = try parse(sampleUsage)
        #expect(result.planBadge == nil && result.fetchedAt == now)
        #expect(result.limits.map(\.id) == ["gemini-5h", "gemini-weekly"])
        #expect(result.limits.map { Int($0.percentUsed.rounded()) } == [31, 72])
        #expect(result.limits.map(\.windowSeconds) == [18000, 604800])
        #expect(result.limits.map(\.group) == [.session, .weekly])
        let resets = ["2026-12-24T17:01:00Z", "2026-12-27T15:41:49Z"].map { ISO8601DateFormatter().date(from: $0) }
        #expect(result.limits.map(\.resetsAt) == resets)
        #expect(result.limits.allSatisfy { $0.model == nil })
    }

    @Test func fractions() throws {
        for (value, used) in [("1", 0.0), ("0", 100.0), ("-0.1", 100.0), ("1.2", 0.0)] {
            let limits = try parse(wrap(row("\"remaining_fraction\":" + value))).limits
            #expect(limits.map(\.percentUsed) == [used])
            #expect(limits.first?.resetsAt == nil)
        }
        let exhausted = try parse(wrap(row(#""reset_time":"2026-12-24T17:01:00Z""#)))
        #expect(exhausted.limits.first?.percentUsed == 100)
    }

    @Test func amountOnly() throws {
        let valid = row(#""remaining_fraction":1"#)
        for fields in [#""remaining_amount":3"#, #""remaining_amount":3,"reset_time":"2026-12-24T17:01:00Z""#] {
            let amount = row(fields).replacingOccurrences(of: "gemini-a", with: "gemini-b")
            #expect(try parse(wrap(amount)).limits.isEmpty)
            #expect(try parse(wrap(amount + "," + valid)).limits.map(\.id) == ["gemini-a"])
        }
    }

    @Test func malformedFields() {
        for fields in [#""name":"none""#, #""remaining_fraction":"1""#, #""remaining_fraction":true"#,
                       #""remaining_fraction":null"#, #""reset_time":"""#, #""reset_time":"not-a-date""#, #""reset_time":123"#] {
            #expect(throws: ProviderError.formatChanged("agy")) { try parse(wrap(row(fields))) }
        }
    }

    @Test func windows() throws {
        let valid = row(#""remaining_fraction":1"#)
        for invalid in [#"{"id":"gemini-b","window":"monthly"}"#, #"{"id":"gemini-b"}"#] {
            #expect(throws: ProviderError.formatChanged("agy")) { try parse(wrap(invalid)) }
            #expect(try parse(wrap(invalid + "," + valid)).limits.map(\.id) == ["gemini-a"])
        }
        let second = valid.replacingOccurrences(of: "gemini-a", with: "gemini-b")
        #expect(try parse(wrap(valid + "," + second)).limits.map(\.id) == ["gemini-a", "gemini-b"])
        #expect(try parse(wrap(valid.replacingOccurrences(of: "gemini-", with: "3p-"))).limits.isEmpty)
        #expect(try parse(#"{"status":"SUCCESS","command":{"data":{"groups":[]}}}"#).limits.isEmpty)
    }

    @Test func malformedResponse() {
        for value in ["", "invalid", "[]", "{}", #"{"status":"SUCCESS"}"#, #"{"status":"SUCCESS","command":1}"#,
                      #"{"status":"SUCCESS","command":{}}"#, #"{"status":"SUCCESS","command":{"data":[]}}"#,
                      #"{"status":"SUCCESS","command":{"data":{}}}"#, #"{"status":"SUCCESS","command":{"data":{"groups":1}}}"#] {
            #expect(throws: ProviderError.formatChanged("agy")) { try parse(value) }
        }
        #expect(throws: ProviderError.network("agy")) { try parse(#"{"status":"ERROR"}"#) }
    }

    @Test func errorStatusPrecedesCommand() {
        for value in [#"{"status":"ERROR"}"#, #"{"status":"ERROR","command":{"name":"usage"}}"#,
                      #"{"status":"ERROR","command":{"name":"usage","data":null}}"#, #"{"status":"ERROR","command":5}"#] {
            #expect(throws: ProviderError.network("agy")) { try parse(value) }
        }
        #expect(throws: ProviderError.formatChanged("agy")) { try parse(#"{"status":5}"#) }
    }

    @Test func unrelatedBucketsAreIgnored() throws {
        let valid = #"{"id":"gemini-5h","window":"5h","remaining_fraction":1}"#
        for other in [#"{"id":"3p-5h","window":5}"#, #"{"window":"5h"}"#, #"{"id":7}"#,
                      #"{"id":"3p-5h","remaining_fraction":"x","reset_time":1}"#] {
            let result = try parse(wrap(valid + "," + other))
            #expect(result.limits.map(\.id) == ["gemini-5h"])
        }
        #expect(throws: ProviderError.formatChanged("agy")) {
            try parse(wrap(#"{"id":"gemini-5h","window":5}"#))
        }
    }

    @Test func versionSignInIsNetwork() async {
        let runner = StubRunner(versionError: .exit(1, "Please sign in"))
        let provider = AntigravityProvider(runner: runner, candidates: ["/bin/sh"])
        await #expect(throws: ProviderError.network("agy")) { try await provider.fetch(now: now) }
    }

    @Test func versions() async throws {
        for version in ["1.5.22", "1.6.4", "1.10.0", "2.0.0", "agy 1.6.4\n"] {
            let provider = AntigravityProvider(runner: StubRunner(version: version), candidates: ["/bin/sh"])
            let snapshot = try await provider.fetch(now: now)
            #expect(snapshot.limits.count == 2)
        }
        for (version, error) in [("1.5.21", ProviderError.outdatedTool), ("dev", .network("agy")), ("", .network("agy"))] {
            let provider = AntigravityProvider(runner: StubRunner(version: version), candidates: ["/bin/sh"])
            await #expect(throws: error) { try await provider.fetch(now: now) }
        }
    }

    @Test func failures() async {
        for (error, expected) in [(CommandError.exit(1, "Error: Please sign in to view account usage. Launch the CLI without arguments to sign in."), ProviderError.authExpired),
                                  (.exit(1, "Sign In"), .authExpired), (.exit(1, "private"), .network("agy")),
                                  (.exit(2, "private"), .network("agy")), (.timedOut, .network("agy"))] {
            let provider = AntigravityProvider(runner: StubRunner(error: error), candidates: ["/bin/sh"])
            await #expect(throws: expected) { try await provider.fetch(now: now) }
        }
    }

    @Test func candidates() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let missing = dir.appendingPathComponent("missing")
        let broken = dir.appendingPathComponent("broken")
        let file = dir.appendingPathComponent("file")
        let link = dir.appendingPathComponent("link")
        try fm.createSymbolicLink(at: broken, withDestinationURL: missing)
        try Data().write(to: file)
        let provider = AntigravityProvider(runner: StubRunner(path: link.path),
                                           candidates: [missing.path, broken.path, dir.path, file.path, link.path])
        await #expect(throws: ProviderError.notSetUp) { try await provider.fetch(now: now) }
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "/bin/sh")
        #expect(provider.executable() == link.path)
        _ = try await provider.fetch(now: now)
    }

    @Test func stubbornProcess() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let start = Date()
        #expect(throws: CommandError.timedOut) {
            try ProcessCommandRunner(timeout: 0.5).run("/bin/sh", ["-c", "trap '' TERM; echo $$ > pid; while :; do :; done"], directory: dir)
        }
        let pid = try #require(Int32(String(contentsOf: dir.appendingPathComponent("pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        let alive = kill(pid, 0) == 0
        if alive { kill(pid, SIGKILL) }
        #expect(!alive)
        #expect((2.4...3.5).contains(Date().timeIntervalSince(start)))
    }

    @Test func inheritedPipe() {
        let start = Date()
        #expect(throws: CommandError.timedOut) {
            try ProcessCommandRunner(timeout: 0.3).run("/bin/sh", ["-c", "sleep 4 & exit 0"])
        }
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test func commandContext() throws {
        let output = try ProcessCommandRunner().run("/bin/sh", ["-c", "read line || echo $PWD:$AGY_TEST:$HOME"],
                                                    environment: ["AGY_TEST": "ok"], directory: URL(fileURLWithPath: "/"))
        let home = try #require(ProcessInfo.processInfo.environment["HOME"])
        #expect(String(decoding: output, as: UTF8.self) == "/:ok:\(home)\n")
        #expect(throws: CommandError.exit(2, "private")) {
            try ProcessCommandRunner().run("/bin/sh", ["-c", "printf private >&2; exit 2"])
        }
    }

    @Test func bothPipes() throws {
        let data = try ProcessCommandRunner().run("/bin/sh", ["-c", "dd if=/dev/zero bs=65536 count=16 >&2; dd if=/dev/zero bs=65536 count=16 2>/dev/null"])
        #expect(data.count == 1048576)
    }

    @MainActor @Test func restoreDelay() {
        let store = UsageStore()
        let snapshot = ProviderSnapshot(provider: .antigravity, planBadge: nil, limits: [], fetchedAt: now, note: nil)
        store.restore([.antigravity: snapshot])
        store.restoreNextAttempts([.antigravity: now.addingTimeInterval(600), .codex: now])
        let delay = ProviderPoller.firstFetchDelay(state: store.states[.antigravity], interval: 300, now: now.addingTimeInterval(25))
        #expect(delay == 275)
        #expect(store.states[.antigravity]?.nextAttemptAt == nil)
        #expect(store.states[.codex]?.nextAttemptAt == now)
    }

    @Test func geminiAge() throws {
        var state = ProviderState()
        state.apply(.success(try parse(sampleUsage)), at: now)
        #expect(!state.isStale(now: now.addingTimeInterval(660)))
        #expect(state.isStale(now: now.addingTimeInterval(661)))
    }
}
