import Testing
import Foundation
@testable import UsageCore

private final class AntigravityFakeHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    var responses: [Int: (Int, Data)] = [:]   // port -> (status, body)
    var requests: [URLRequest] { lock.withLock { _requests } }
    var ports: [Int] { requests.compactMap { $0.url?.port } }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { _requests.append(request) }
        guard let port = request.url?.port, let (status, body) = responses[port] else { throw URLError(.cannotConnectToHost) }
        return (body, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private struct AntigravityFakeRunner: CommandRunner {
    var ps: Result<String, CommandError> = .success("")
    var lsof: Result<String, CommandError> = .success("")
    var env: Result<String, CommandError> = .success("")
    func run(_ executable: String, _ arguments: [String]) throws -> Data {
        let result = executable.hasSuffix("ps") ? (arguments.contains("-E") ? env : ps) : lsof
        return Data(try result.get().utf8)
    }
}

private final class AntigravityRecordingRunner: CommandRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [(String, [String])] = []
    var calls: [(String, [String])] { lock.withLock { _calls } }
    var list = psLine
    var env = ""
    func run(_ executable: String, _ arguments: [String]) throws -> Data {
        lock.withLock { _calls.append((executable, arguments)) }
        if executable.hasSuffix("ps") { return Data((arguments.contains("-E") ? env : list).utf8) }
        return Data(lsofLines([100]).utf8)
    }
}

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func iso(_ offset: TimeInterval) -> String {
    Date(timeIntervalSince1970: 1_800_000_000 + offset).formatted(Date.ISO8601FormatStyle())
}

private func model(_ label: String, fraction: Double?, reset: String?, modelId: String? = "gemini-test") -> String {
    var quota: [String] = []
    if let reset { quota.append("\"resetTime\":\"\(reset)\"") }
    if let fraction { quota.append("\"remainingFraction\":\(fraction)") }
    let idJSON = modelId.map { ",\"modelId\":\"\($0)\"" } ?? ""
    return "{\"label\":\"\(label)\"\(idJSON),\"quotaInfo\":{\(quota.joined(separator: ","))}}"
}

private func body(models: [String], tier: String? = "Google AI Pro") -> Data {
    let tierJSON = tier.map { ",\"userTier\":{\"name\":\"\($0)\"}" } ?? ""
    return Data("{\"userStatus\":{\"planStatus\":{}\(tierJSON),\"cascadeModelConfigData\":{\"clientModelConfigs\":[\(models.joined(separator: ","))]}}}".utf8)
}

private let psLine = "85713 /Applications/Antigravity.app/Contents/Resources/app/extensions/antigravity/bin/language_server --standalone --https_server_port 0 --csrf_token abc --app_data_dir antigravity --host_bridge_url=http://127.0.0.1:58971"

private let hubPsLine = "123 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --subclient_type hub --read_host_bridge_token_from_stdin"

private func lsofLines(_ ports: [Int]) -> String {
    "COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME\n" + ports.map {
        "language_ 85713 user   12u  IPv4 0x1      0t0  TCP 127.0.0.1:\($0) (LISTEN)"
    }.joined(separator: "\n")
}

@Suite struct AntigravityTests {
    @Test func filtersByModelIdNotLabel() throws {
        let reset = iso(3600)
        let data = body(models: [
            model("Gemini 4 Neon (High)", fraction: 0.5, reset: reset, modelId: "gemini-4-neon-high"),
            model("Claude Opus 5.5 (High)", fraction: 0.2, reset: reset, modelId: "claude-opus-5-5-high"),
            model("GPT-OSS 120B (Medium)", fraction: 0.1, reset: reset, modelId: "gpt-oss-120b-medium"),
            model("Gemini Lookalike (High)", fraction: 0.3, reset: reset, modelId: "other-model"),
            model("Renamed (High)", fraction: 0.4, reset: reset, modelId: "gemini-renamed-high"),
            model("No Id (High)", fraction: 0.4, reset: reset, modelId: nil),
        ])
        let labels = try AntigravityParser.parse(data, now: now).limits.map(\.label)
        #expect(labels == ["Gemini 4 Neon · 5-hour", "Renamed · 5-hour"])
    }

    @Test func onlyNonGeminiIsEmptyNotError() throws {
        let data = body(models: [model("Claude Opus 5.5 (High)", fraction: 0.2, reset: iso(3600), modelId: "claude-opus-5-5-high")])
        #expect(try AntigravityParser.parse(data, now: now).limits.isEmpty)
    }

    @Test func noModelIdAnywhereIsFormatChanged() {
        let data = body(models: [model("Gemini 4 Neon (High)", fraction: 0.5, reset: iso(3600), modelId: nil)])
        #expect(throws: ProviderError.formatChanged("antigravity.modelId")) {
            try AntigravityParser.parse(data, now: now)
        }
    }

    @Test func antigravityCardTitle() {
        #expect(ProviderID.antigravity.displayName == "Gemini (Antigravity)")
    }

    @Test func psParsesBothFlagForms() {
        #expect(AntigravityProcess.parse(psOutput: psLine)?.csrfToken == "abc")
        #expect(AntigravityProcess.parse(psOutput: psLine)?.pid == 85713)
        let eq = "  42 /x/bin/language_server --csrf_token=abc --foo bar"
        #expect(AntigravityProcess.parse(psOutput: eq)?.csrfToken == "abc")
        #expect(AntigravityProcess.parse(psOutput: "1 /sbin/launchd\n2 /usr/bin/foo --csrf_token abc") == nil)
        // language_server only mentioned in an argument, not the executable
        #expect(AntigravityProcess.parse(psOutput: "3 /bin/tail --csrf_token abc /var/log/language_server.log") == nil)
    }

    @Test func lsofPorts() {
        let out = """
        language_ 1 u 12u IPv4 0x1 0t0 TCP 127.0.0.1:58972 (LISTEN)
        language_ 1 u 13u IPv4 0x2 0t0 TCP 127.0.0.1:58973 (LISTEN)
        language_ 1 u 14u IPv6 0x3 0t0 TCP [::1]:5000 (LISTEN)
        """
        #expect(AntigravityProcess.ports(lsofOutput: out) == [58972, 58973])
    }

    @Test func groupsByFamilyAndReset() throws {
        let reset = iso(3600)
        let data = body(models: [
            model("Claude Opus 5.5 (Low)", fraction: 1, reset: reset),
            model("Claude Opus 5.5 (Medium)", fraction: 0.7, reset: reset),
            model("Claude Opus 5.5 (High)", fraction: 0.9, reset: reset),
        ])
        let result = try AntigravityParser.parse(data, now: now)
        #expect(result.limits.count == 1)
        let limit = result.limits[0]
        #expect(limit.label == "Claude Opus 5.5 · 5-hour")
        #expect(limit.group == .session)
        #expect(abs(limit.percentUsed - 30) < 0.0001)
        #expect(limit.id == "Claude Opus 5.5|\(reset)")
        #expect(result.limits.allSatisfy { $0.model == nil })
        #expect(limit.resetsAt == Date(timeIntervalSince1970: 1_800_003_600))
    }

    @Test func weeklyWindow() throws {
        let data = body(models: [model("Gemini 4 Pro (High)", fraction: 0.5, reset: iso(7 * 86400))])
        let limit = try AntigravityParser.parse(data, now: now).limits[0]
        #expect(limit.label == "Gemini 4 Pro · Weekly")
        #expect(limit.group == .weekly)
    }

    @Test func fullyUsedModelOmitsFraction() throws {
        let data = body(models: [model("Claude Opus 5.5 (High)", fraction: nil, reset: iso(100))])
        #expect(try AntigravityParser.parse(data, now: now).limits[0].percentUsed == 100)
    }

    @Test func emptyQuotaSkipped() throws {
        let data = body(models: [model("Gemini 4 Carbon", fraction: nil, reset: nil),
                                 model("Other (High)", fraction: 0.5, reset: iso(100))])
        let limits = try AntigravityParser.parse(data, now: now).limits
        #expect(limits.map(\.label) == ["Other · 5-hour"])
    }

    @Test func allResetTimesUnparseableIsFormatChanged() {
        let data = body(models: [model("A (High)", fraction: 0.5, reset: "not-a-date")])
        #expect(throws: ProviderError.formatChanged("antigravity.resetTime")) {
            try AntigravityParser.parse(data, now: now)
        }
    }

    @Test func allEmptyQuotaIsNotError() throws {
        let data = body(models: [model("A (High)", fraction: nil, reset: nil)])
        #expect(try AntigravityParser.parse(data, now: now).limits.isEmpty)
        #expect(try AntigravityParser.parse(body(models: []), now: now).limits.isEmpty)
    }

    @Test func parsesFractionalAndZTimestamps() throws {
        let data = body(models: [model("A (High)", fraction: 0.5, reset: "2027-01-15T08:00:00.123Z")])
        #expect(try AntigravityParser.parse(data, now: now).limits.count == 1)
    }

    @Test func badgeFromTier() throws {
        let data = body(models: [])
        #expect(try AntigravityParser.parse(data, now: now).planBadge == "PRO")
        #expect(try AntigravityParser.parse(body(models: [], tier: nil), now: now).planBadge == nil)
    }

    @Test func missingModelConfigIsFormatChanged() {
        let data = Data(#"{"userStatus":{"name":"x"}}"#.utf8)
        #expect(throws: ProviderError.formatChanged("antigravity.models")) {
            try AntigravityParser.parse(data, now: now)
        }
    }

    @Test func psLimitedToCurrentUser() async throws {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let runner = AntigravityRecordingRunner()
        _ = try await AntigravityProvider(runner: runner, http: http, uid: 501).fetch(now: now)
        let first = try #require(runner.calls.first)
        #expect(first.0 == "/bin/ps")
        #expect(first.1 == ["-x", "-U", "501", "-o", "pid=,args="])
    }

    @Test func notRunningWhenNoProcess() async {
        let provider = AntigravityProvider(runner: AntigravityFakeRunner(ps: .success("1 /sbin/launchd\n")),
                                           http: AntigravityFakeHTTP())
        await #expect(throws: ProviderError.notRunning) { try await provider.fetch(now: now) }
    }

    @Test func notRunningWhenCommandFails() async {
        let provider = AntigravityProvider(runner: AntigravityFakeRunner(ps: .failure(.timedOut)),
                                           http: AntigravityFakeHTTP())
        await #expect(throws: ProviderError.notRunning) { try await provider.fetch(now: now) }
        let provider2 = AntigravityProvider(runner: AntigravityFakeRunner(ps: .success(psLine), lsof: .failure(.exit(1))),
                                            http: AntigravityFakeHTTP())
        await #expect(throws: ProviderError.notRunning) { try await provider2.fetch(now: now) }
    }

    @Test func triesNextPort() async throws {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (500, Data())
        http.responses[101] = (200, Data("not json".utf8))
        http.responses[102] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let runner = AntigravityFakeRunner(ps: .success(psLine), lsof: .success(lsofLines([100, 101, 102])))
        let provider = AntigravityProvider(runner: runner, http: http)

        let snap = try await provider.fetch(now: now)
        #expect(snap.provider == .antigravity)
        #expect(snap.planBadge == "PRO")
        #expect(http.ports == [100, 101, 102])
        let req = http.requests[0]
        #expect(req.httpMethod == "POST")
        #expect(req.url?.absoluteString == "https://127.0.0.1:100/exa.language_server_pb.LanguageServerService/GetUserStatus")
        #expect(req.value(forHTTPHeaderField: "X-Codeium-Csrf-Token") == "abc")
        #expect(req.value(forHTTPHeaderField: "Connect-Protocol-Version") == "1")
        #expect(req.value(forHTTPHeaderField: "Content-Type") == "application/json")

        _ = try await provider.fetch(now: now)
        #expect(http.ports.dropFirst(3).first == 102)
    }

    @Test func allPortsFailIsNotRunning() async {
        let runner = AntigravityFakeRunner(ps: .success(psLine), lsof: .success(lsofLines([100, 101])))
        let provider = AntigravityProvider(runner: runner, http: AntigravityFakeHTTP())
        await #expect(throws: ProviderError.notRunning) { try await provider.fetch(now: now) }
    }

    @Test func missingModelsStopsPortSearch() async {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, Data(#"{"userStatus":{}}"#.utf8))
        http.responses[101] = (200, body(models: []))
        let runner = AntigravityFakeRunner(ps: .success(psLine), lsof: .success(lsofLines([100, 101])))
        let provider = AntigravityProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.formatChanged("antigravity.models")) { try await provider.fetch(now: now) }
        #expect(http.ports == [100])
    }

    @Test func sixHourBoundary() throws {
        func limit(_ offset: TimeInterval) throws -> UsageLimit {
            try AntigravityParser.parse(body(models: [model("A (High)", fraction: 0.5, reset: iso(offset))]), now: now).limits[0]
        }
        #expect(try limit(21600).group == .session)
        #expect(try limit(21600).label == "A · 5-hour")
        #expect(try limit(21601).group == .weekly)
        #expect(try limit(20 * 3600).label == "A · Weekly")
    }

    @Test func rememberedWeeklyStaysWeekly() async throws {
        let reset = iso(7 * 86400)
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: reset)]))
        let runner = AntigravityFakeRunner(ps: .success(psLine), lsof: .success(lsofLines([100])))
        let provider = AntigravityProvider(runner: runner, http: http)

        #expect(try await provider.fetch(now: now).limits[0].group == .weekly)
        let later = try await provider.fetch(now: now.addingTimeInterval(7 * 86400 - 7200))
        #expect(later.limits[0].group == .weekly)
        #expect(later.limits[0].label == "A · Weekly")
    }

    @Test func forgetsAbsentIds() async throws {
        let reset = iso(7 * 86400)
        let http = AntigravityFakeHTTP()
        let runner = AntigravityFakeRunner(ps: .success(psLine), lsof: .success(lsofLines([100])))
        let provider = AntigravityProvider(runner: runner, http: http)

        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: reset)]))
        _ = try await provider.fetch(now: now)
        http.responses[100] = (200, body(models: [model("B (High)", fraction: 0.5, reset: iso(100))]))
        _ = try await provider.fetch(now: now)
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: reset)]))
        let again = try await provider.fetch(now: now.addingTimeInterval(7 * 86400 - 7200))
        #expect(again.limits[0].group == .session)
    }

    @Test func envTokenParsing() {
        #expect(AntigravityProcess.envToken(psEnvOutput: "/x/language_server --hub FOO=1 ANTIGRAVITY_SERVER_CSRF_TOKEN=tok1 BAR=2") == "tok1")
        #expect(AntigravityProcess.envToken(psEnvOutput: "ANTIGRAVITY_SERVER_CSRF_TOKEN=a x ANTIGRAVITY_SERVER_CSRF_TOKEN=b") == "b")
        #expect(AntigravityProcess.envToken(psEnvOutput: "ANTIGRAVITY_SERVER_CSRF_TOKEN= FOO=1") == nil)
        #expect(AntigravityProcess.envToken(psEnvOutput: "FOO=1 BAR=2") == nil)
        #expect(AntigravityProcess.envToken(psEnvOutput: "XANTIGRAVITY_SERVER_CSRF_TOKEN=a") == nil)
        #expect(AntigravityProcess.envToken(psEnvOutput: "x ANTIGRAVITY_SERVER_CSRF_TOKEN=argv ANTIGRAVITY_SERVER_CSRF_TOKEN=") == nil)
        #expect(AntigravityProcess.envToken(psEnvOutput: "x HOME=/y ANTIGRAVITY_SERVER_CSRF_TOKEN=ab==") == "ab==")
    }

    @Test func parseHubLineHasNilToken() {
        let result = AntigravityProcess.parse(psOutput: hubPsLine)
        #expect(result?.pid == 123)
        #expect(result?.csrfToken == nil)
    }

    @Test func parsePrefersLineWithArgvToken() {
        let result = AntigravityProcess.parse(psOutput: hubPsLine + "\n" + psLine)
        #expect(result?.pid == 85713)
        #expect(result?.csrfToken == "abc")
    }

    @Test func hubFetchUsesEnvToken() async throws {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let runner = AntigravityRecordingRunner()
        runner.list = hubPsLine
        runner.env = hubPsLine + " HOME=/x ANTIGRAVITY_SERVER_CSRF_TOKEN=envtok"
        _ = try await AntigravityProvider(runner: runner, http: http).fetch(now: now)
        #expect(http.requests[0].value(forHTTPHeaderField: "X-Codeium-Csrf-Token") == "envtok")
        let envCalls = runner.calls.filter { $0.1.contains("-E") }
        #expect(envCalls.count == 1)
        #expect(envCalls[0].0 == "/bin/ps")
        #expect(envCalls[0].1 == ["-E", "-ww", "-o", "args=", "-p", "123"])
        let lsofCalls = runner.calls.filter { $0.0.hasSuffix("lsof") }
        #expect(lsofCalls.count == 1)
        let lsofArgs = lsofCalls[0].1
        #expect(lsofArgs.firstIndex(of: "-p").map { lsofArgs[$0 + 1] } == "123")
    }

    @Test func parseSkipsNonAntigravityTokenlessServer() {
        let windsurf = "50 /Applications/Windsurf.app/Contents/Resources/app/extensions/windsurf/bin/language_server_macos_arm --api_server_url https://x"
        #expect(AntigravityProcess.parse(psOutput: windsurf + "\n" + hubPsLine)?.pid == 123)
        #expect(AntigravityProcess.parse(psOutput: windsurf) == nil)
    }

    @Test func parsePrefersHubAmongAntigravityTokenless() {
        let plain = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone"
        let beta = "20 /Applications/Antigravity Beta.app/Contents/Resources/bin/language_server --standalone --subclient_type=hub"
        #expect(AntigravityProcess.parse(psOutput: plain + "\n" + hubPsLine)?.pid == 123)
        #expect(AntigravityProcess.parse(psOutput: plain + "\n" + beta)?.pid == 20)
        #expect(AntigravityProcess.parse(psOutput: plain + "\n" + "30 /Applications/Antigravity.app/x/language_server --a")?.pid == 10)
    }

    @Test func windsurfArgvTokenDoesNotBeatAntigravityHub() {
        let windsurfToken = "5 /Applications/Windsurf.app/x/language_server_macos_arm --csrf_token wtok"
        let result = AntigravityProcess.parse(psOutput: windsurfToken + "\n" + hubPsLine)
        #expect(result?.pid == 123)
        #expect(result?.csrfToken == nil)
    }

    @Test func antigravityArgvTokenBeatsAntigravityTokenless() {
        let plain = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone"
        let result = AntigravityProcess.parse(psOutput: hubPsLine + "\n" + plain + "\n" + psLine)
        #expect(result?.pid == 85713)
        #expect(result?.csrfToken == "abc")
    }

    @Test func nonAntigravityArgvTokenAloneIsReturned() {
        let old = "5 /opt/ag/language_server_macos_arm --csrf_token otok"
        let result = AntigravityProcess.parse(psOutput: old)
        #expect(result?.pid == 5)
        #expect(result?.csrfToken == "otok")
    }

    @Test func antigravityPathMatchIsStrict() {
        #expect(AntigravityProcess.parse(psOutput: "1 /Users/x/AntigravityStuff.app.bak/bin/language_server --a") == nil)
        #expect(AntigravityProcess.parse(psOutput: "2 /Applications/NotAntigravity.app/Contents/bin/language_server --a") == nil)
        #expect(AntigravityProcess.parse(psOutput: "3 /Applications/antigravity.app/Contents/bin/language_server --a") == nil)
    }

    @Test func hubbleIsNotHub() {
        let hubble = "10 /Applications/Antigravity.app/Contents/bin/language_server --subclient_type hubble"
        let plain = "20 /Applications/Antigravity.app/Contents/bin/language_server --standalone"
        #expect(AntigravityProcess.parse(psOutput: hubble + "\n" + plain)?.pid == 10)
        #expect(AntigravityProcess.parse(psOutput: plain + "\n" + hubble)?.pid == 20)
    }

    @Test func windsurfHubDoesNotBeatAntigravityPlain() {
        let windsurfHub = "5 /Applications/Windsurf.app/x/language_server_macos_arm --subclient_type hub"
        let plain = "20 /Applications/Antigravity.app/Contents/bin/language_server --standalone"
        #expect(AntigravityProcess.parse(psOutput: windsurfHub + "\n" + plain)?.pid == 20)
    }

    @Test func hubFetchTargetsAntigravityPidNotWindsurf() async throws {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let runner = AntigravityRecordingRunner()
        runner.list = "999 /Applications/Windsurf.app/x/language_server_macos_arm --api_server_url https://x\n" + hubPsLine
        runner.env = hubPsLine + " ANTIGRAVITY_SERVER_CSRF_TOKEN=envtok"
        _ = try await AntigravityProvider(runner: runner, http: http).fetch(now: now)
        let lsofArgs = try #require(runner.calls.first { $0.0.hasSuffix("lsof") }).1
        #expect(lsofArgs.firstIndex(of: "-p").map { lsofArgs[$0 + 1] } == "123")
        let envArgs = try #require(runner.calls.first { $0.1.contains("-E") }).1
        #expect(envArgs.firstIndex(of: "-p").map { envArgs[$0 + 1] } == "123")
    }

    @Test func hubWithoutEnvTokenIsNotRunning() async {
        let runner = AntigravityFakeRunner(ps: .success(hubPsLine), lsof: .success(lsofLines([100])),
                                           env: .success("123 language_server HOME=/x"))
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let provider = AntigravityProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.notRunning) { try await provider.fetch(now: now) }
        #expect(http.requests.isEmpty)
    }

    @Test func hubEnvPsFailureIsNotRunning() async {
        let runner = AntigravityFakeRunner(ps: .success(hubPsLine), lsof: .success(lsofLines([100])),
                                           env: .failure(.exit(1)))
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let provider = AntigravityProvider(runner: runner, http: http)
        await #expect(throws: ProviderError.notRunning) { try await provider.fetch(now: now) }
        #expect(http.requests.isEmpty)
    }

    @Test func argvTokenSkipsEnvPs() async throws {
        let http = AntigravityFakeHTTP()
        http.responses[100] = (200, body(models: [model("A (High)", fraction: 0.5, reset: iso(100))]))
        let runner = AntigravityRecordingRunner()
        _ = try await AntigravityProvider(runner: runner, http: http).fetch(now: now)
        #expect(!runner.calls.contains { $0.1.contains("-E") })
    }
}
