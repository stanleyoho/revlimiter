import Foundation
import Testing
import UsageCore

@Suite(.serialized) @MainActor
struct UpdateCheckTests {
    private static let releaseRoot = "https://github.com/stanleyoho/revlimiter/releases/"
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let day: TimeInterval = 86_400

    @Test func firstRunSendsExpectedRequestAndPersistsNumericUpgrade() async throws {
        try await withChecker(running: "1.9.0", body: Self.release("v1.10.0")) { checker, defaults, client in
            #expect(checker.visibleRelease == nil)
            let notification = await checker.checkIfDue(now: Self.now)
            let release = try #require(notification)
            #expect(release.version == "1.10.0")
            #expect(release.url.absoluteString == Self.releaseRoot + "tag/v1.10.0")
            #expect(defaults.object(forKey: "updateLastCheck") as? Date == Self.now)
            #expect(defaults.string(forKey: "updateLatestVersion") == "1.10.0")
            #expect(defaults.string(forKey: "updateLatestURL") == Self.releaseRoot + "tag/v1.10.0")
            #expect(defaults.object(forKey: "updateNotifiedVersion") == nil)
            let requests = await client.requests
            #expect(requests.count == 1)
            let request = try #require(requests.first)
            #expect(request.url?.absoluteString == "https://api.github.com/repos/stanleyoho/revlimiter/releases/latest")
            #expect(request.httpMethod == "GET")
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
            #expect(request.value(forHTTPHeaderField: "User-Agent") == AppIdentity.userAgent)
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
            #expect(!request.httpShouldHandleCookies)
            let restarted = UpdateChecker(runningVersion: "1.9.0", defaults: defaults, client: client)
            #expect(restarted.visibleRelease == release)
        }
    }

    @Test(arguments: ["", "{", "[]", #"{"html_url":"https://github.com/stanleyoho/revlimiter/releases/tag/v1.2.0"}"#,
                      #"{"tag_name":"v1.2.0"}"#, #"{"tag_name":12,"html_url":"https://github.com/stanleyoho/revlimiter/releases/tag/v1.2.0"}"#,
                      #"{"tag_name":"v1.2.0","html_url":12}"#])
    func invalidJSONPreservesSavedRelease(_ body: String) async throws {
        try await withChecker(body: body) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
        }
    }

    @Test(arguments: [301, 302, 403, 404, 429, 500, 503])
    func non200PreservesSavedReleaseAndRetriesAfterOneDay(_ status: Int) async throws {
        try await withChecker(status: status, body: Self.release()) { checker, defaults, client in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
            try await Self.expectDailyRetry(checker, defaults, client)
        }
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .timedOut])
    func clientErrorsPreserveSavedReleaseAndRetryAfterOneDay(_ error: URLError.Code) async throws {
        try await withChecker(error: error) { checker, defaults, client in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
            try await Self.expectDailyRetry(checker, defaults, client)
        }
    }

    @Test(arguments: ["v1.2.0-rc.1", "1.2.0+build", "1.2", "latest", "v1.2.-1", "v1.2.+0", "v1.2.0\n", "1..2.0"])
    func unusableTagsPreserveSavedRelease(_ tag: String) async throws {
        try await withChecker(body: Self.release(tag)) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
        }
    }

    @Test(arguments: ["prerelease", "draft"])
    func nonStableReleaseFlagsPreserveSavedRelease(_ flag: String) async throws {
        try await withChecker(body: Self.release(flag: flag)) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
        }
    }

    @Test(arguments: ["https://example.com/releases/tag/v1.2.0",
                      "http://github.com/stanleyoho/revlimiter/releases/tag/v1.2.0",
                      "https://github.com/stanleyoho/another/releases/tag/v1.2.0",
                      "https://github.com/stanleyoho/revlimiter/releases/../../another",
                      "https://github.com/stanleyoho/revlimiter/releases/%2e%2e/%2e%2e/another"])
    func untrustedURLsCannotReplaceSavedReleaseOrBeOpened(_ url: String) async throws {
        try await withChecker(body: Self.release(url: url)) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease?.version == "1.1.0")
            #expect(UpdateChecker.validatedReleaseURL(url) == nil)
            defaults.set(url, forKey: "updateLatestURL")
            #expect(checker.visibleRelease == nil)
        }
    }

    @Test(arguments: ["1.0.0", "v0.9.0"])
    func currentOrOlderRemoteClearsSavedRelease(_ tag: String) async throws {
        try await withChecker(body: Self.release(tag)) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(checker.visibleRelease == nil)
            #expect(defaults.object(forKey: "updateLatestVersion") == nil)
            #expect(defaults.object(forKey: "updateLatestURL") == nil)
        }
    }

    @Test(arguments: [nil, "0.0.0", "dev", "v1.0.0", "1.0.0-rc.1"] as [String?])
    func devBuildNeverChecksOrShowsSavedRelease(_ version: String?) async throws {
        try await withChecker(running: version, body: Self.release()) { checker, defaults, client in
            Self.seedRelease(defaults)
            #expect(checker.runningVersion == nil)
            #expect(checker.visibleRelease == nil)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(await client.requests.isEmpty)
            #expect(defaults.object(forKey: "updateLastCheck") == nil)
        }
    }

    @Test func disabledChecksHideSavedReleaseUntilReenabled() async throws {
        try await withChecker(body: Self.release()) { checker, defaults, client in
            Self.seedRelease(defaults)
            defaults.set(false, forKey: "checkForUpdates")
            #expect(checker.visibleRelease == nil)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(await client.requests.isEmpty)
            #expect(defaults.object(forKey: "updateLastCheck") == nil)
            defaults.set(true, forKey: "checkForUpdates")
            #expect(checker.visibleRelease?.version == "1.1.0")
            #expect(await checker.checkIfDue(now: Self.now)?.version == "1.2.0")
        }
    }

    @Test func disablingDuringSendDiscardsResponse() async throws {
        try await withChecker(body: Self.release()) { checker, defaults, client in
            await client.setOnSend { defaults.set(false, forKey: "checkForUpdates") }
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(await client.requests.count == 1)
            #expect(defaults.object(forKey: "updateLastCheck") as? Date == Self.now)
            #expect(defaults.object(forKey: "updateLatestVersion") == nil)
        }
    }

    @Test func notificationRemainsEligibleUntilMarked() async throws {
        try await withChecker(body: Self.release()) { checker, defaults, client in
            #expect(await checker.checkIfDue(now: Self.now)?.version == "1.2.0")
            #expect(defaults.object(forKey: "updateNotifiedVersion") == nil)
            #expect(await checker.checkIfDue(now: Self.now.addingTimeInterval(Self.day))?.version == "1.2.0")

            checker.markNotified("1.2.0")
            #expect(defaults.string(forKey: "updateNotifiedVersion") == "1.2.0")
            #expect(await checker.checkIfDue(now: Self.now.addingTimeInterval(2 * Self.day)) == nil)

            await client.setBody(Self.release("1.3.0"))
            #expect(await checker.checkIfDue(now: Self.now.addingTimeInterval(3 * Self.day))?.version == "1.3.0")
        }
    }

    @Test func clockRollbackMakesCheckDue() async throws {
        try await withChecker(body: Self.release()) { checker, defaults, client in
            defaults.set(Self.now.addingTimeInterval(1), forKey: "updateLastCheck")
            #expect(await checker.checkIfDue(now: Self.now)?.version == "1.2.0")
            #expect(await client.requests.count == 1)
            #expect(defaults.object(forKey: "updateLastCheck") as? Date == Self.now)
        }
    }

    @Test(arguments: ["1.1.0", "1.2.0"])
    func installedVersionIsNotShownOrNotified(_ running: String) async throws {
        try await withChecker(running: running, body: Self.release("v1.1.0")) { checker, defaults, _ in
            Self.seedRelease(defaults)
            #expect(checker.visibleRelease == nil)
            #expect(await checker.checkIfDue(now: Self.now) == nil)
            #expect(defaults.object(forKey: "updateNotifiedVersion") == nil)
        }
    }

    @Test func dismissalPersistsUntilNewerReleaseAndNotificationsAreDeduplicated() async throws {
        try await withChecker(body: Self.release()) { checker, defaults, client in
            #expect(await checker.checkIfDue(now: Self.now)?.version == "1.2.0")
            checker.markNotified("1.2.0")
            checker.dismissVisibleRelease()
            #expect(defaults.string(forKey: "updateDismissedVersion") == "1.2.0")
            let restarted = UpdateChecker(runningVersion: "1.0.0", defaults: defaults, client: client)
            #expect(restarted.visibleRelease == nil)
            #expect(await restarted.checkIfDue(now: Self.now.addingTimeInterval(Self.day)) == nil)
            #expect(await client.requests.count == 2)
            #expect(restarted.visibleRelease == nil)

            await client.setBody(Self.release("1.3.0"))
            #expect(await restarted.checkIfDue(now: Self.now.addingTimeInterval(2 * Self.day))?.version == "1.3.0")
            #expect(restarted.visibleRelease?.version == "1.3.0")
            restarted.markNotified("1.3.0")
            #expect(defaults.string(forKey: "updateNotifiedVersion") == "1.3.0")

            await client.setBody(Self.release("v1.1.0"))
            #expect(await restarted.checkIfDue(now: Self.now.addingTimeInterval(3 * Self.day)) == nil)
            #expect(restarted.visibleRelease == nil)
            #expect(defaults.string(forKey: "updateNotifiedVersion") == "1.3.0")
        }
    }

    private static func expectDailyRetry(_ checker: UpdateChecker, _ defaults: UserDefaults, _ client: FakeUpdateHTTPClient) async throws {
        #expect(defaults.object(forKey: "updateLastCheck") as? Date == now)
        #expect(await client.requests.count == 1)
        #expect(await checker.checkIfDue(now: now.addingTimeInterval(day - 1)) == nil)
        #expect(await client.requests.count == 1)
        let retry = now.addingTimeInterval(day)
        #expect(await checker.checkIfDue(now: retry) == nil)
        #expect(await client.requests.count == 2)
        #expect(defaults.object(forKey: "updateLastCheck") as? Date == retry)
    }

    private static func seedRelease(_ defaults: UserDefaults) {
        defaults.set("1.1.0", forKey: "updateLatestVersion")
        defaults.set(releaseRoot + "tag/v1.1.0", forKey: "updateLatestURL")
    }

    private static func release(_ tag: String = "v1.2.0", url: String? = nil, flag: String? = nil) -> String {
        var object: [String: Any] = [
            "tag_name": tag,
            "html_url": url ?? releaseRoot + "tag/" + tag
        ]
        if let flag { object[flag] = true }
        return String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    private func withChecker(
        running: String? = "1.0.0", status: Int = 200, body: String = "", error: URLError.Code? = nil,
        function: String = #function,
        _ test: @MainActor (UpdateChecker, UserDefaults, FakeUpdateHTTPClient) async throws -> Void
    ) async throws {
        let suite = "UpdateCheckTests.\(function)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let client = FakeUpdateHTTPClient(status: status, body: body, error: error)
        let checker = UpdateChecker(runningVersion: running, defaults: defaults, client: client)
        try await test(checker, defaults, client)
    }
}

private actor FakeUpdateHTTPClient: HTTPClient {
    private let status: Int
    private var body: String
    private let error: URLError.Code?
    private var onSend: (@MainActor @Sendable () -> Void)?
    private(set) var requests: [URLRequest] = []

    init(status: Int, body: String, error: URLError.Code?) {
        self.status = status
        self.body = body
        self.error = error
    }

    func setBody(_ body: String) { self.body = body }

    func setOnSend(_ action: @escaping @MainActor @Sendable () -> Void) { onSend = action }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        await onSend?()
        if let error { throw URLError(error) }
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (Data(body.utf8), response)
    }
}
