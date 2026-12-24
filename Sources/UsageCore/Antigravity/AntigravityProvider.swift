import Foundation

public struct AntigravityProvider: UsageProvider {
    public let id: ProviderID = .antigravity
    private let runner: any CommandRunner
    private let candidates: [String]

    public init(runner: any CommandRunner = ProcessCommandRunner(timeout: 20),
                candidates: [String] = [
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy").path,
                    "/opt/homebrew/bin/agy", "/usr/local/bin/agy"
                ]) {
        self.runner = runner
        self.candidates = candidates
    }

    func executable() -> String? {
        candidates.first { path in
            let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            return (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                && FileManager.default.isExecutableFile(atPath: resolved.path)
        }
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        guard let path = executable() else { throw .notSetUp }
        let version = try invoke(path, ["--version"])
        guard let match = String(decoding: version, as: UTF8.self).firstMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/) else {
            throw .network("agy")
        }
        let parts = match.output.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 3 else { throw .network("agy") }
        if parts.lexicographicallyPrecedes([1, 5, 22]) { throw .outdatedTool }
        let data = try invoke(path, ["--log-file", "/dev/null", "usage", "--json"])
        return try AgyUsageParser.parse(data, now: now)
    }

    private func invoke(_ path: String, _ arguments: [String]) throws(ProviderError) -> Data {
        do {
            return try runner.run(path, arguments, environment: ["AGY_CLI_DISABLE_AUTO_UPDATE": "true"],
                                  directory: URL(fileURLWithPath: "/"))
        } catch CommandError.exit(_, let message) {
            if arguments.contains("usage"), message.localizedCaseInsensitiveContains("sign in") {
                throw .authExpired
            }
            throw .network("agy")
        } catch {
            throw .network("agy")
        }
    }
}
