import Testing
import Foundation
@testable import UsageCore

final class CodexFakeHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    var status = 200
    var headers: [String: String] = [:]
    var body = Data()
    var error: URLError?
    var requests: [URLRequest] { lock.withLock { _requests } }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { _requests.append(request) }
        if let error { throw error }
        return (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
    }
}

private let weeklyOnly = Data("""
{"plan_type":"prolite","rate_limit":{"allowed":true,"limit_reached":false,
"primary_window":{"used_percent":30,"limit_window_seconds":604800,"reset_after_seconds":100,"reset_at":1794985208},
"secondary_window":null}}
""".utf8)

private let fiveHourSecondaryJSON = Data("""
{"plan_type":"plus","rate_limit":{
"primary_window":{"used_percent":30,"limit_window_seconds":604800,"reset_at":1794985208},
"secondary_window":{"used_percent":12.5,"limit_window_seconds":18000,"reset_at":1794900000}}}
""".utf8)

private let authJSON = Data(#"{"tokens":{"access_token":"test-token","account_id":"acct-test"}}"#.utf8)
private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let utc = TimeZone(secondsFromGMT: 0)!

private func tempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("codex-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

private func logLine(percent: Double, timestamp: String?) -> String {
    let ts = timestamp.map { "\"timestamp\":\"\($0)\"," } ?? ""
    return "{\(ts)\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"limit_id\":\"codex\",\"limit_name\":null,\"primary\":{\"used_percent\":\(percent),\"window_minutes\":10080,\"resets_at\":1794985208},\"secondary\":null,\"credits\":{\"has_credits\":false},\"plan_type\":\"prolite\"}}}"
}

private func write(_ text: String, to url: URL, modified: Date) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
}

private func makeProvider(status: Int = 200, sessions: URL, error: URLError? = nil, authDir: URL? = nil)
    throws -> (CodexProvider, CodexFakeHTTP) {
    let dir = try authDir ?? tempDir()
    let auth = dir.appendingPathComponent("auth.json")
    try authJSON.write(to: auth)
    let http = CodexFakeHTTP()
    http.status = status
    http.body = weeklyOnly
    http.error = error
    return (CodexProvider(http: http, authFile: auth, sessionsDir: sessions, timeZone: utc), http)
}

@Suite struct CodexTests {
    @Test func parsesWeeklyPrimary() throws {
        let r = try CodexUsageParser.parse(weeklyOnly)
        #expect(r.planBadge == "PRO LITE")
        #expect(r.limits == [UsageLimit(id: "primary", label: "Weekly", group: .weekly, percentUsed: 30,
                                        resetsAt: Date(timeIntervalSince1970: 1794985208), windowSeconds: 604800)])
    }

    @Test func fiveHourSecondary() throws {
        let r = try CodexUsageParser.parse(fiveHourSecondaryJSON)
        #expect(r.planBadge == "PLUS")
        #expect(r.limits.map(\.id) == ["primary", "secondary"])
        #expect(r.limits[1].label == "5-hour")
        #expect(r.limits[1].group == .session)
        #expect(r.limits[1].percentUsed == 12.5)
    }

    @Test func apiParserPreservesBothWindowLengths() throws {
        let result = try CodexUsageParser.parse(fiveHourSecondaryJSON)
        #expect(result.limits.map(\.windowSeconds) == [604800, 18000])
    }

    @Test func logParserConvertsBothWindowLengthsFromMinutes() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let line = #"{"payload":{"rate_limits":{"primary":{"used_percent":28,"window_minutes":10080},"secondary":{"used_percent":85,"window_minutes":300}}}}"#
        try write(line + "\n", to: dir.appendingPathComponent("usage.jsonl"), modified: now)
        let result = try #require(CodexLogParser.latest(sessionsDir: dir))
        #expect(result.limits.map(\.windowSeconds) == [604800, 18000])
    }

    @Test func unknownWindowAndPlanFallbacks() throws {
        let data = Data(#"{"plan_type":"team_plus","rate_limit":{"primary_window":{"used_percent":1,"limit_window_seconds":86400,"reset_at":1}}}"#.utf8)
        let r = try CodexUsageParser.parse(data)
        #expect(r.planBadge == "TEAM PLUS")
        #expect(r.limits[0].label == "24h window")
        #expect(r.limits[0].group == .other)
    }

    @Test func missingRateLimitIsFormatChange() {
        #expect(throws: ProviderError.formatChanged("codex.rate_limit")) {
            try CodexUsageParser.parse(Data(#"{"plan_type":"pro"}"#.utf8))
        }
    }

    @Test func logLatestLine() throws {
        let dir = try tempDir()
        try write(logLine(percent: 10, timestamp: nil) + "\n", to: dir.appendingPathComponent("2026/11/16/old.jsonl"),
                  modified: Date(timeIntervalSince1970: 1_000))
        try write(logLine(percent: 20, timestamp: "2026-11-17T01:00:00Z") + "\n"
                  + logLine(percent: 42, timestamp: "2026-11-17T02:30:00.500Z") + "\n{\"other\":1}\n",
                  to: dir.appendingPathComponent("2026/11/17/new.jsonl"), modified: Date(timeIntervalSince1970: 2_000))
        let found = try #require(CodexLogParser.latest(sessionsDir: dir))
        #expect(found.limits.count == 1)
        #expect(found.limits[0].percentUsed == 42)
        #expect(found.limits[0].label == "Weekly")
        #expect(found.limits[0].resetsAt == Date(timeIntervalSince1970: 1794985208))
        #expect(found.loggedAt == DateParsing.iso8601("2026-11-17T02:30:00.500Z"))
    }

    @Test func logSkipsNewestFileWithoutRateLimits() throws {
        let dir = try tempDir()
        try write(logLine(percent: 7, timestamp: nil) + "\n", to: dir.appendingPathComponent("a.jsonl"),
                  modified: Date(timeIntervalSince1970: 1_000))
        try write("{\"x\":1}\n", to: dir.appendingPathComponent("b.jsonl"), modified: Date(timeIntervalSince1970: 2_000))
        let found = try #require(CodexLogParser.latest(sessionsDir: dir))
        #expect(found.limits[0].percentUsed == 7)
        #expect(found.loggedAt == Date(timeIntervalSince1970: 1_000))
    }

    @Test(arguments: ["2026-11-17T02:32:00Z", "2026-11-17T16:00:00Z"])
    func codexLogFallbackUsesDataTime(currentTime: String) async throws {
        let sessions = try tempDir()
        try write(logLine(percent: 42, timestamp: "2026-11-17T02:30:00Z") + "\n",
                  to: sessions.appendingPathComponent("s.jsonl"), modified: now)
        let http = CodexFakeHTTP()
        http.status = 500
        let authDir = try tempDir()
        let auth = authDir.appendingPathComponent("auth.json")
        try authJSON.write(to: auth)
        let timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
        let zonedProvider = CodexProvider(http: http, authFile: auth, sessionsDir: sessions, timeZone: timeZone)
        let pollTime = try #require(DateParsing.iso8601(currentTime))
        let loggedAt = try #require(DateParsing.iso8601("2026-11-17T02:30:00Z"))
        let snap = try await zonedProvider.fetch(now: pollTime)
        let nextDay = currentTime == "2026-11-17T16:00:00Z"
        #expect(snap.note == (nextDay ? "from codex log (11-17 10:30)" : "from codex log (10:30)"))
        #expect(snap.fetchedAt == loggedAt)
        var state = ProviderState()
        state.apply(.success(snap), at: pollTime)
        #expect(state.isStale(now: pollTime) == nextDay)
        #expect(snap.planBadge == nil)
        #expect(snap.limits[0].percentUsed == 42)
    }

    @Test func authExpiredFallbackSaysSo() async throws {
        let sessions = try tempDir()
        try write(logLine(percent: 42, timestamp: "2026-11-17T02:30:00Z") + "\n",
                  to: sessions.appendingPathComponent("s.jsonl"), modified: now)
        let (provider, _) = try makeProvider(status: 401, sessions: sessions)
        let snap = try await provider.fetch(now: now)
        #expect(snap.note?.hasPrefix("Signed out") == true)
        #expect(snap.note?.contains("02:30") == true)
    }

    @Test func noNetworkNoLogRethrows() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let (provider, _) = try makeProvider(status: 500, sessions: missing)
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now) }
        let (offline, _) = try makeProvider(sessions: missing, error: URLError(.notConnectedToInternet))
        await #expect { try await offline.fetch(now: now) } throws: { error in
            if case ProviderError.network = error { return true } else { return false }
        }
    }

    @Test func notSetUpWithLogsUsesPlainNote() async throws {
        let sessions = try tempDir()
        try write(logLine(percent: 42, timestamp: "2026-11-17T02:30:00Z") + "\n",
                  to: sessions.appendingPathComponent("s.jsonl"), modified: now)
        let http = CodexFakeHTTP()
        let provider = CodexProvider(http: http, authFile: sessions.appendingPathComponent("auth.json"),
                                     sessionsDir: sessions, timeZone: utc)
        let snap = try await provider.fetch(now: now)
        #expect(snap.note == "from codex log (11-17 02:30)")
        #expect(http.requests.isEmpty)
    }

    @Test func malformedAuthFileStaysAuthExpired() async throws {
        let dir = try tempDir()
        let auth = dir.appendingPathComponent("auth.json")
        try Data("{}".utf8).write(to: auth)
        let http = CodexFakeHTTP()
        let provider = CodexProvider(http: http, authFile: auth, sessionsDir: dir, timeZone: utc)
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now) }
        #expect(http.requests.isEmpty)
    }

    @Test func rateLimitedMapsTo429() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let (provider, _) = try makeProvider(status: 429, sessions: missing)
        await #expect(throws: ProviderError.rateLimited(retryAfter: nil)) { try await provider.fetch(now: now) }
    }

    @Test func sendsAccountHeader() async throws {
        let (provider, http) = try makeProvider(sessions: try tempDir())
        let snap = try await provider.fetch(now: now)
        let req = try #require(http.requests.first)
        #expect(req.value(forHTTPHeaderField: "ChatGPT-Account-Id") == "acct-test")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(req.url?.absoluteString == "https://chatgpt.com/backend-api/wham/usage")
        #expect(snap.note == nil)
        #expect(snap.planBadge == "PRO LITE")
    }

    @Test func sendsUserAgent() async throws {
        let (provider, http) = try makeProvider(sessions: try tempDir())
        _ = try await provider.fetch(now: now)
        let req = try #require(http.requests.first)
        #expect(req.value(forHTTPHeaderField: "User-Agent") == "Revlimiter/dev")
    }

    @Test func malformedWindowIsFormatChanged() {
        let data = Data(#"{"rate_limit":{"primary_window":{"used_percent":"x","limit_window_seconds":604800}}}"#.utf8)
        #expect(throws: ProviderError.formatChanged("codex.rate_limit.primary_window")) {
            try CodexUsageParser.parse(data)
        }
    }

    @Test func noUsableWindowsIsFormatChanged() {
        let data = Data(#"{"rate_limit":{"primary_window":null,"secondary_window":null}}"#.utf8)
        #expect(throws: ProviderError.formatChanged("codex.rate_limit")) {
            try CodexUsageParser.parse(data)
        }
    }

    @Test func largeFileTailIsRead() throws {
        let dir = try tempDir()
        let filler = String(repeating: "x", count: 99)
        let text = (0..<12_000).map { _ in "{\"f\":\"\(filler)\"}" }.joined(separator: "\n")
            + "\n" + logLine(percent: 55, timestamp: "2026-11-17T03:00:00Z") + "\n"
        #expect(text.utf8.count > 1_000_000)
        try write(text, to: dir.appendingPathComponent("big.jsonl"), modified: now)
        let found = try #require(CodexLogParser.latest(sessionsDir: dir))
        #expect(found.limits[0].percentUsed == 55)
    }

    @Test func partialLineAcrossChunkBoundary() throws {
        let dir = try tempDir()
        // The target line is ~400 bytes, far longer than the 64-byte chunk.
        try write("{\"a\":1}\n" + logLine(percent: 61, timestamp: "2026-11-17T03:00:00Z") + "\n{\"b\":2}\n",
                  to: dir.appendingPathComponent("s.jsonl"), modified: now)
        let found = try #require(CodexLogParser.latest(sessionsDir: dir, chunkSize: 64))
        #expect(found.limits[0].percentUsed == 61)
    }

    @Test func rateLimitSkipsNetworkUntilRetryAfter() async throws {
        let sessions = try tempDir()
        try write(logLine(percent: 42, timestamp: "2026-11-17T02:30:00Z") + "\n",
                  to: sessions.appendingPathComponent("s.jsonl"), modified: now)
        let (provider, http) = try makeProvider(status: 429, sessions: sessions)
        http.headers = ["Retry-After": "300"]
        _ = try await provider.fetch(now: now)
        #expect(http.requests.count == 1)
        let snap = try await provider.fetch(now: now.addingTimeInterval(60))
        #expect(http.requests.count == 1)
        #expect(snap.note?.hasPrefix("from codex log") == true)
        _ = try await provider.fetch(now: now.addingTimeInterval(301))
        #expect(http.requests.count == 2)
    }

    @Test func backoffWithoutLogRethrowsLastError() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let (provider, http) = try makeProvider(status: 500, sessions: missing)
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now) }
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now.addingTimeInterval(5)) }
        #expect(http.requests.count == 1)
    }

    @Test func successResetsBackoff() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let (provider, http) = try makeProvider(status: 500, sessions: missing)
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now) }
        // 1 failure -> 60 s wait, no log -> rethrows without a request
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now.addingTimeInterval(31)) }
        #expect(http.requests.count == 1)
        http.status = 200
        _ = try await provider.fetch(now: now.addingTimeInterval(61))
        #expect(http.requests.count == 2)
        http.status = 500
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now.addingTimeInterval(62)) }
        #expect(http.requests.count == 3)
        // With reset: failures == 1, wait until +122. Without reset: failures == 2, wait until +182.
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now.addingTimeInterval(123)) }
        #expect(http.requests.count == 4)
    }

    @Test func authFileChangeBypassesBackoff() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let dir = try tempDir()
        let (provider, http) = try makeProvider(status: 401, sessions: missing, authDir: dir)
        let authURL = dir.appendingPathComponent("auth.json")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: authURL.path)
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now) }
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now.addingTimeInterval(5)) }
        #expect(http.requests.count == 1)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2_000)], ofItemAtPath: authURL.path)
        http.status = 200
        let snap = try await provider.fetch(now: now.addingTimeInterval(31))
        #expect(http.requests.count == 2)
        #expect(snap.note == nil)
    }

    @Test func notSetUpWhenAuthFileMissingDoesNotBackOff() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)")
        let dir = try tempDir()
        let http = CodexFakeHTTP()
        http.body = weeklyOnly
        let authURL = dir.appendingPathComponent("auth.json")
        let provider = CodexProvider(http: http, authFile: authURL, sessionsDir: missing, timeZone: utc)
        await #expect(throws: ProviderError.notSetUp) { try await provider.fetch(now: now) }
        #expect(http.requests.isEmpty)
        try authJSON.write(to: authURL)
        _ = try await provider.fetch(now: now.addingTimeInterval(31))
        #expect(http.requests.count == 1)
    }
}
