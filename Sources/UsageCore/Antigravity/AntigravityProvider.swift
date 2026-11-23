import Foundation

/// Remembers the last port that answered. `Mutex` needs macOS 15; this target is macOS 14.
private final class PortBox: @unchecked Sendable {
    private let lock = NSLock()
    private var port: Int?
    private var windows: [String: LimitGroup] = [:]
    var value: Int? {
        get { lock.withLock { port } }
        set { lock.withLock { port = newValue } }
    }
    var knownWindows: [String: LimitGroup] {
        get { lock.withLock { windows } }
        set { lock.withLock { windows = newValue } }
    }
}

public final class AntigravityProvider: UsageProvider {
    public let id: ProviderID = .antigravity
    private let runner: any CommandRunner
    private let http: any HTTPClient
    private let lastPort = PortBox()

    private let uid: uid_t

    public init(runner: any CommandRunner, http: any HTTPClient, uid: uid_t = getuid()) {
        self.runner = runner
        self.http = http
        self.uid = uid
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        // Re-discover every time: after Antigravity restarts both the CSRF token and the ports change. The token is
        // on the command line, or (hub mode) in ANTIGRAVITY_SERVER_CSRF_TOKEN in the process environment.
        guard let psData = try? runner.run("/bin/ps", ["-x", "-U", String(uid), "-o", "pid=,args="]),
              let process = AntigravityProcess.parse(psOutput: String(decoding: psData, as: UTF8.self))
        else { throw .notRunning }

        // Hub mode keeps the token in the environment of this one pid; never read any other process's env.
        let csrf: String
        if let token = process.csrfToken {
            csrf = token
        } else if let envData = try? runner.run("/bin/ps", ["-E", "-ww", "-o", "args=", "-p", String(process.pid)]),
                  let token = AntigravityProcess.envToken(psEnvOutput: String(decoding: envData, as: UTF8.self)) {
            csrf = token
        } else {
            throw .notRunning
        }

        guard let lsofData = try? runner.run("/usr/sbin/lsof", ["-nP", "-a", "-p", String(process.pid), "-iTCP", "-sTCP:LISTEN"])
        else { throw .notRunning }

        var ports = AntigravityProcess.ports(lsofOutput: String(decoding: lsofData, as: UTF8.self))
        if let last = lastPort.value, let index = ports.firstIndex(of: last) {
            ports.remove(at: index)
            ports.insert(last, at: 0)
        }

        for port in ports {
            guard let body = await query(port: port, csrf: csrf) else { continue }
            let parsed = try AntigravityParser.parse(body, now: now, knownWindows: lastPort.knownWindows)
            lastPort.value = port
            // Keep only ids present in this response so absent windows are classified fresh next time.
            lastPort.knownWindows = Dictionary(parsed.limits.map { ($0.id, $0.group) }, uniquingKeysWith: { a, _ in a })
            return ProviderSnapshot(provider: .antigravity, planBadge: parsed.planBadge,
                                    limits: parsed.limits, fetchedAt: now, note: nil)
        }
        throw .notRunning
    }

    /// Returns the body only for a 2xx response that is valid JSON; otherwise nil so the caller tries the next port.
    private func query(port: Int, csrf: String) async -> Data? {
        var request = URLRequest(url: URL(string: "https://127.0.0.1:\(port)/exa.language_server_pb.LanguageServerService/GetUserStatus")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        request.setValue(csrf, forHTTPHeaderField: "X-Codeium-Csrf-Token")
        request.httpBody = Data(#"{"metadata":{"ideName":"antigravity","extensionName":"antigravity","locale":"en"}}"#.utf8)
        guard let (data, response) = try? await http.send(request),
              (200..<300).contains(response.statusCode),
              (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
        return data
    }
}
