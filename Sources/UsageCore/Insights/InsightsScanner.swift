import Foundation

public struct InsightsScanResult: Equatable, Sendable {
    public var reports: [InsightsSource: InsightsReport]
    public var generatedAt: Date
    /// Files that could not be read; they never fail the scan.
    public var skippedFiles: Int
}

/// Finds the three agents' logs and builds one report per agent. Results stay in memory.
public struct InsightsScanner: Sendable {
    private let fileSystem: any InsightsFileSystem
    private let home: URL
    private let clock: @Sendable () -> Date
    private let timeZone: TimeZone

    public init(fileSystem: any InsightsFileSystem = LocalInsightsFileSystem(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser,
                clock: @escaping @Sendable () -> Date = { Date() },
                timeZone: TimeZone = .current) {
        self.fileSystem = fileSystem
        self.home = home
        self.clock = clock
        self.timeZone = timeZone
    }

    var claudeRoot: URL { home.appendingPathComponent(".claude/projects") }
    var codexRoot: URL { home.appendingPathComponent(".codex/sessions") }
    var geminiHistory: URL { home.appendingPathComponent(".gemini/antigravity-cli/history.jsonl") }

    /// Returns nil, without calling the file system at all, while Insights is off.
    public func scan(enabled: Bool, isCancelled: @Sendable () -> Bool = { false }) -> InsightsScanResult? {
        guard enabled else { return nil }
        let now = clock()
        var skipped = 0
        var seen = Set<String>()
        var reports: [InsightsSource: InsightsReport] = [:]

        func collect(_ source: InsightsSource, files: [URL], countFailures: Bool = true,
                     parse: (URL, (InsightEvent) -> Void) throws -> Void) {
            var events: [InsightEvent] = []
            for file in files {
                if isCancelled() { return }
                do {
                    try parse(file) { event in
                        if let key = event.dedupeKey, !seen.insert(key).inserted { return }
                        events.append(event)
                    }
                } catch {
                    if countFailures { skipped += 1 }
                }
            }
            reports[source] = InsightsAggregator(timeZone: timeZone).report(source: source, events: events, now: now)
        }

        collect(.claude, files: claudeFiles(&skipped)) { url, emit in
            var parser = ClaudeInsightsParser()
            try fileSystem.forEachLine(at: url) { parser.consume($0) }
            parser.finish().forEach(emit)
        }
        if isCancelled() { return nil }
        collect(.codex, files: codexFiles(&skipped)) { url, emit in
            var parser = CodexInsightsParser()
            try fileSystem.forEachLine(at: url) { parser.consume($0) }
            parser.finish().forEach(emit)
        }
        if isCancelled() { return nil }
        // A missing history file just means Antigravity was never used; it is not a skipped file.
        collect(.gemini, files: [geminiHistory], countFailures: false) { url, emit in
            try fileSystem.forEachLine(at: url) { line in
                if let event = GeminiInsightsParser.parse(line: line) { emit(event) }
            }
        }
        if isCancelled() { return nil }
        return InsightsScanResult(reports: reports, generatedAt: now, skippedFiles: skipped)
    }

    /// `~/.claude/projects/*/*.jsonl`
    private func claudeFiles(_ skipped: inout Int) -> [URL] {
        guard let projects = try? fileSystem.listDirectory(claudeRoot) else { return [] }
        var files: [URL] = []
        for project in projects where project.isDirectory {
            do {
                files += try fileSystem.listDirectory(project.url)
                    .filter { !$0.isDirectory && $0.url.pathExtension == "jsonl" }.map(\.url)
            } catch { skipped += 1 }
        }
        return files.sorted { $0.path < $1.path }
    }

    /// `~/.codex/sessions/**/rollout-*.jsonl`
    private func codexFiles(_ skipped: inout Int) -> [URL] {
        var files: [URL] = []
        var pending = [codexRoot]
        var first = true
        while let dir = pending.popLast() {
            guard let entries = try? fileSystem.listDirectory(dir) else {
                if !first { skipped += 1 }
                first = false
                continue
            }
            first = false
            for entry in entries {
                if entry.isDirectory { pending.append(entry.url) }
                else if entry.url.pathExtension == "jsonl", entry.url.lastPathComponent.hasPrefix("rollout-") {
                    files.append(entry.url)
                }
            }
        }
        return files.sorted { $0.path < $1.path }
    }
}
