import Testing
import Foundation
@testable import UsageCore

final class ClaudeFakeRunner: CommandRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [(String, [String])] = []
    var result: Result<Data, CommandError>
    init(_ result: Result<Data, CommandError>) { self.result = result }
    var calls: [(String, [String])] { lock.withLock { _calls } }
    func run(_ executable: String, _ arguments: [String]) throws -> Data {
        lock.withLock { _calls.append((executable, arguments)) }
        return try result.get()
    }
}

final class ClaudeFakeHTTP: HTTPClient, @unchecked Sendable {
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
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        return (body, resp)
    }
}

private let usageJSON = Data("""
{"limits":[
{"kind":"session","group":"session","percent":8,"severity":"normal","resets_at":"2026-11-17T06:49:59.980953+00:00","scope":null},
{"kind":"weekly_all","group":"weekly","percent":10,"severity":"normal","resets_at":"2026-11-18T08:00:00+00:00","scope":null},
{"kind":"weekly_scoped","group":"weekly","percent":0,"resets_at":"2026-11-18T08:00:00+00:00","scope":{"model":{"display_name":"Fable"}}}
]}
""".utf8)

private func credsData(expiresAt: Date, tier: String? = "default_claude_max_5x") -> Data {
    let ms = Int(expiresAt.timeIntervalSince1970 * 1000)
    let tierPart = tier.map { ",\"rateLimitTier\":\"\($0)\"" } ?? ""
    return Data("{\"claudeAiOauth\":{\"accessToken\":\"test-token\",\"expiresAt\":\(ms)\(tierPart)}}\n".utf8)
}

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func makeProvider(expiresIn: TimeInterval = 3600, status: Int = 200,
                          headers: [String: String] = [:]) -> (ClaudeProvider, ClaudeFakeRunner, ClaudeFakeHTTP) {
    let runner = ClaudeFakeRunner(.success(credsData(expiresAt: now.addingTimeInterval(expiresIn))))
    let http = ClaudeFakeHTTP()
    http.status = status
    http.headers = headers
    http.body = usageJSON
    return (ClaudeProvider(runner: runner, http: http), runner, http)
}

@Suite struct ClaudeTests {
    @Test func mapsThreeKnownKinds() throws {
        let limits = try ClaudeUsageParser.parse(usageJSON)
        #expect(limits.map(\.label) == ["5-hour", "Weekly · all models", "Weekly · Fable"])
        #expect(limits.map(\.percentUsed) == [8, 10, 0])
        #expect(limits.map(\.id) == ["session", "weekly_all", "weekly_scoped:Fable"])
        #expect(limits.map(\.group) == [.session, .weekly, .weekly])
    }

    @Test func scopedLimitCarriesModel() throws {
        let limits = try ClaudeUsageParser.parse(usageJSON)
        #expect(limits.map(\.model) == [nil, nil, "Fable"])
    }

    @Test func scopedWithoutNameIsOtherModel() throws {
        let data = Data(#"{"limits":[{"kind":"weekly_scoped","group":"weekly","percent":5,"resets_at":"2026-11-18T08:00:00Z","scope":null}]}"#.utf8)
        let limits = try ClaudeUsageParser.parse(data)
        #expect(limits.map(\.model) == ["Other models"])
        #expect(limits.map(\.label) == ["Weekly · other models"])
    }

    @Test func scopedBlankNameIsOtherModel() throws {
        let data = Data(#"{"limits":[{"kind":"weekly_scoped","group":"weekly","percent":5,"resets_at":"2026-11-18T08:00:00Z","scope":{"model":{"display_name":"  "}}}]}"#.utf8)
        let limits = try ClaudeUsageParser.parse(data)
        #expect(limits.map(\.model) == ["Other models"])
        #expect(limits.map(\.label) == ["Weekly · other models"])
        #expect(limits.map(\.id) == ["weekly_scoped"])
    }

    @Test func unknownKindKept() throws {
        let data = Data(#"{"limits":[{"kind":"monthly_x","group":"weekly","percent":40,"resets_at":"2026-11-18T08:00:00Z"}]}"#.utf8)
        let limits = try ClaudeUsageParser.parse(data)
        #expect(limits.count == 1)
        #expect(limits[0].id == "monthly_x")
        #expect(limits[0].label == "monthly_x")
        #expect(limits[0].group == .weekly)
    }

    @Test func unknownGroupIsOther() throws {
        let data = Data(#"{"limits":[{"kind":"zzz","group":"daily","percent":1}]}"#.utf8)
        #expect(try ClaudeUsageParser.parse(data)[0].group == .other)
    }

    @Test func missingPercentSkipped() throws {
        let data = Data(#"{"limits":[{"kind":"session","group":"session"},{"kind":"weekly_all","group":"weekly","percent":5}]}"#.utf8)
        let limits = try ClaudeUsageParser.parse(data)
        #expect(limits.map(\.id) == ["weekly_all"])
    }

    @Test func missingLimitsIsFormatChanged() {
        #expect(throws: ProviderError.formatChanged("claude.limits")) {
            try ClaudeUsageParser.parse(Data("{}".utf8))
        }
    }

    @Test func allEntriesUnparseableIsFormatChanged() {
        #expect(throws: ProviderError.formatChanged("claude.limits")) {
            try ClaudeUsageParser.parse(Data(#"{"limits":[{"kind":"session","utilization":8}]}"#.utf8))
        }
    }

    @Test func emptyLimitsIsFormatChanged() {
        #expect(throws: ProviderError.formatChanged("claude.limits")) {
            try ClaudeUsageParser.parse(Data(#"{"limits":[]}"#.utf8))
        }
    }

    @Test func parsesBothTimestampForms() throws {
        let limits = try ClaudeUsageParser.parse(usageJSON)
        #expect(limits[0].resetsAt != nil)
        #expect(limits[1].resetsAt != nil)
    }

    @Test func badge() {
        #expect(ClaudePlanBadge.from(tier: "default_claude_max_5x") == "MAX 5X")
        #expect(ClaudePlanBadge.from(tier: "default_claude_max_20x") == "MAX 20X")
        #expect(ClaudePlanBadge.from(tier: "default_claude_pro") == "PRO")
        #expect(ClaudePlanBadge.from(tier: "something_else") == nil)
        #expect(ClaudePlanBadge.from(tier: nil) == nil)
    }

    @Test func credentialsMissingTokenIsFormatChanged() {
        #expect(throws: ProviderError.formatChanged("claude.credentials")) {
            try ClaudeCredentials.parse(Data(#"{"claudeAiOauth":{}}"#.utf8))
        }
    }

    @Test func readsKeychainEveryFetch() async throws {
        let (provider, runner, _) = makeProvider()
        _ = try await provider.fetch(now: now)
        _ = try await provider.fetch(now: now)
        #expect(runner.calls.count == 2)
        for call in runner.calls {
            #expect(call.0 == "/usr/bin/security")
            #expect(call.1 == ["find-generic-password", "-s", "Claude Code-credentials", "-w"])
        }
    }

    @Test func fetchBuildsSnapshot() async throws {
        let (provider, _, _) = makeProvider()
        let snap = try await provider.fetch(now: now)
        #expect(snap.provider == .claude)
        #expect(snap.planBadge == "MAX 5X")
        #expect(snap.limits.count == 3)
        #expect(snap.fetchedAt == now)
    }

    @Test func expiredTokenSkipsNetwork() async {
        let (provider, _, http) = makeProvider(expiresIn: -10)
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now) }
        #expect(http.requests.count == 0)
    }

    @Test func notSetUpWhenKeychainItemMissing() async {
        let runner = ClaudeFakeRunner(.failure(.exit(44)))
        let http = ClaudeFakeHTTP()
        let provider = ClaudeProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.notSetUp) { try await provider.fetch(now: now) }
        #expect(http.requests.isEmpty)
    }

    @Test func otherKeychainExitStaysAuthExpired() async {
        let runner = ClaudeFakeRunner(.failure(.exit(1)))
        let http = ClaudeFakeHTTP()
        let provider = ClaudeProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now) }
        #expect(http.requests.count == 0)
    }

    @Test func keychainTimeoutIsNetwork() async {
        let runner = ClaudeFakeRunner(.failure(.timedOut))
        let http = ClaudeFakeHTTP()
        let provider = ClaudeProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.network("keychain timeout")) { try await provider.fetch(now: now) }
        #expect(http.requests.count == 0)
    }

    @Test func sendsHeaders() async throws {
        let (provider, _, http) = makeProvider()
        _ = try await provider.fetch(now: now)
        let req = try #require(http.requests.first)
        #expect(req.url?.absoluteString == "https://api.anthropic.com/api/oauth/usage")
        #expect(req.httpMethod == "GET")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
        #expect(req.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
        #expect(req.value(forHTTPHeaderField: "User-Agent") == "Revlimiter/dev")
    }

    @Test func status401IsAuthExpired() async {
        let (provider, _, _) = makeProvider(status: 401)
        await #expect(throws: ProviderError.authExpired) { try await provider.fetch(now: now) }
    }

    @Test func status429ReadsRetryAfter() async {
        let (provider, _, _) = makeProvider(status: 429, headers: ["Retry-After": "90"])
        await #expect(throws: ProviderError.rateLimited(retryAfter: 90)) { try await provider.fetch(now: now) }
    }

    @Test func status429WithoutRetryAfterIsNil() async {
        let (provider, _, _) = makeProvider(status: 429, headers: ["Retry-After": "soon"])
        await #expect(throws: ProviderError.rateLimited(retryAfter: nil)) { try await provider.fetch(now: now) }
    }

    @Test func status500IsHTTP() async {
        let (provider, _, _) = makeProvider(status: 500)
        await #expect(throws: ProviderError.http(500)) { try await provider.fetch(now: now) }
    }

    @Test func urlErrorIsNetwork() async {
        let (provider, _, http) = makeProvider()
        http.error = URLError(.notConnectedToInternet)
        do {
            _ = try await provider.fetch(now: now)
            Issue.record("expected throw")
        } catch {
            guard case .network = error else { Issue.record("wrong error \(error)"); return }
        }
    }
}
