import Foundation

public struct ClaudeProvider: UsageProvider {
    public let id: ProviderID = .claude
    private let runner: any CommandRunner
    private let http: any HTTPClient

    public init(runner: any CommandRunner, http: any HTTPClient) {
        self.runner = runner
        self.http = http
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        // Re-read the keychain every time: claude may have refreshed the token since the last poll.
        let raw: Data
        do {
            raw = try runner.run("/usr/bin/security",
                                 ["find-generic-password", "-s", "Claude Code-credentials", "-w"])
        } catch CommandError.exit(44) {
            throw .notSetUp
        } catch CommandError.timedOut {
            throw .network("keychain timeout")
        } catch {
            throw .authExpired
        }
        let creds = try ClaudeCredentials.parse(raw)
        guard creds.expiresAt > now else { throw .authExpired }

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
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

        let limits = try ClaudeUsageParser.parse(body)
        return ProviderSnapshot(provider: .claude, planBadge: ClaudePlanBadge.from(tier: creds.rateLimitTier),
                                limits: limits, fetchedAt: now, note: nil)
    }
}
