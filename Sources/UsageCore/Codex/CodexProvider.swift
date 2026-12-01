import Foundation

private final class BackoffBox: @unchecked Sendable {
    private let lock = NSLock()
    private var failures = 0
    private var next = Date.distantPast
    private var lastError: ProviderError?
    private var authStamp: Date?   // auth.json mtime when an HTTP 401/403 happened

    /// Returns the error to replay while backing off. A changed auth.json lets the attempt through.
    func blocked(now: Date, currentAuthStamp: Date?) -> ProviderError? {
        lock.withLock {
            guard now < next else { return nil }
            if let authStamp, authStamp != currentAuthStamp { return nil }
            return lastError
        }
    }

    func failed(_ error: ProviderError, now: Date, authStamp: Date?) {
        lock.withLock {
            failures += 1
            var retryAfter: TimeInterval?
            if case .rateLimited(let value) = error { retryAfter = value }
            next = now.addingTimeInterval(BackoffPolicy.interval(afterFailures: failures, retryAfter: retryAfter))
            lastError = error
            self.authStamp = error == .authExpired ? authStamp : nil
        }
    }

    func succeeded() {
        lock.withLock { failures = 0; next = .distantPast; lastError = nil; authStamp = nil }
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
        // attributesOfItem, not URL.resourceValues: the latter caches per URL value.
        let stamp = (try? FileManager.default.attributesOfItem(atPath: authFile.path))?[.modificationDate] as? Date
        do throws(ProviderError) {
            let auth = try readAuth()
            if let waiting = backoff.blocked(now: now, currentAuthStamp: stamp) { throw waiting }
            do {
                let snapshot = try await fetchFromNetwork(auth: auth, now: now)
                backoff.succeeded()
                return snapshot
            } catch {
                backoff.failed(error, now: now, authStamp: stamp)
                throw error
            }
        } catch {
            failure = error
        }
        guard let logged = CodexLogParser.latest(sessionsDir: sessionsDir) else { throw failure }
        let time = timeText(logged.loggedAt, now: now)
        let note = failure == .authExpired
            ? String(localized: "Signed out: open codex once to fix. Showing data from the codex log (\(time))")
            : String(localized: "from codex log (\(time))")
        return ProviderSnapshot(provider: .codex, planBadge: nil, limits: logged.limits,
                                fetchedAt: logged.loggedAt, note: note)
    }

    /// Re-read every time: codex may have refreshed the token since the last poll.
    private func readAuth() throws(ProviderError) -> CodexAuth {
        do {
            return try CodexAuth.parse(Data(contentsOf: authFile))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            throw .notSetUp
        } catch {
            throw .authExpired
        }
    }

    private func fetchFromNetwork(auth: CodexAuth, now: Date) async throws(ProviderError) -> ProviderSnapshot {
        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(auth.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(auth.accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        request.setValue(AppIdentity.userAgent, forHTTPHeaderField: "User-Agent")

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

    private func timeText(_ date: Date, now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "HH:mm" : "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
