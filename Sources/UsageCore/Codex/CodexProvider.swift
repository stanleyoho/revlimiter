import Foundation

private final class BackoffBox: @unchecked Sendable {
    private let lock = NSLock()
    private var failures = 0
    private var next = Date.distantPast
    private var lastError: ProviderError?

    func blocked(now: Date) -> ProviderError? {
        lock.withLock { now < next ? lastError : nil }
    }

    func failed(_ error: ProviderError, now: Date) {
        lock.withLock {
            failures += 1
            var retryAfter: TimeInterval?
            if case .rateLimited(let value) = error { retryAfter = value }
            next = now.addingTimeInterval(BackoffPolicy.interval(afterFailures: failures, retryAfter: retryAfter))
            lastError = error
        }
    }

    func succeeded() {
        lock.withLock { failures = 0; next = .distantPast; lastError = nil }
    }
}

public final class CodexProvider: UsageProvider, @unchecked Sendable {
    public let id: ProviderID = .codex
    private let http: any HTTPClient
    private let authFile: URL
    private let sessionsDir: URL
    private let timeZone: TimeZone
    private let backoff = BackoffBox()

    public init(http: any HTTPClient, authFile: URL, sessionsDir: URL, timeZone: TimeZone = .current) {
        self.http = http
        self.authFile = authFile
        self.sessionsDir = sessionsDir
        self.timeZone = timeZone
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        let failure: ProviderError
        if let waiting = backoff.blocked(now: now) {
            failure = waiting
        } else {
            do {
                let snapshot = try await fetchFromNetwork(now: now)
                backoff.succeeded()
                return snapshot
            } catch {
                backoff.failed(error, now: now)
                failure = error
            }
        }
        guard let logged = CodexLogParser.latest(sessionsDir: sessionsDir) else { throw failure }
        let time = timeText(logged.loggedAt)
        let note = failure == .authExpired
            ? "登入過期：開一下 codex 就會恢復。目前是 codex log（\(time)）的資料"
            : "來自 codex log（\(time)）"
        return ProviderSnapshot(provider: .codex, planBadge: nil, limits: logged.limits,
                                fetchedAt: now, note: note)
    }

    private func fetchFromNetwork(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        // Re-read every time: codex may have refreshed the token since the last poll.
        guard let raw = try? Data(contentsOf: authFile) else { throw .authExpired }
        let auth = try CodexAuth.parse(raw)

        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(auth.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(auth.accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        request.setValue("AIUsageBar/0.1", forHTTPHeaderField: "User-Agent")

        let body: Data, response: HTTPURLResponse
        do {
            (body, response) = try await http.send(request)
        } catch {
            throw .network((error as? URLError)?.localizedDescription ?? "request failed")
        }

        switch response.statusCode {
        case 200..<300: break
        case 401, 403: throw .authExpired
        case 429:
            throw .rateLimited(retryAfter: response.value(forHTTPHeaderField: "Retry-After")
                .flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) })
        default: throw .http(response.statusCode)
        }

        let parsed = try CodexUsageParser.parse(body)
        return ProviderSnapshot(provider: .codex, planBadge: parsed.planBadge, limits: parsed.limits,
                                fetchedAt: now, note: nil)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
