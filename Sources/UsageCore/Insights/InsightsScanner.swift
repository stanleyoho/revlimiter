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
    /// `isCancelled` is checked before every directory listing, every file and every 256 lines;
    /// once it is true the scan stops, touches no further file and returns nil.
    public func scan(enabled: Bool, isCancelled: @Sendable () -> Bool = { false }) -> InsightsScanResult? {
        guard enabled, !isCancelled() else { return nil }
        let now = clock()
        var skipped = 0
        var seen = Set<String>()
        var reports: [InsightsSource: InsightsReport] = [:]
        var cancelled = false

        /// Lists a directory unless cancelled. nil = cancelled or unreadable (`failed` tells which).
        func list(_ url: URL, failed: inout Bool) -> [InsightsDirectoryEntry]? {
            if isCancelled() { cancelled = true; return nil }
            do { return try fileSystem.listDirectory(url) } catch { failed = true; return nil }
        }

        func readLines(_ url: URL, _ handle: (Data) -> Void) throws {
            var count = 0
            try fileSystem.forEachLine(at: url) { line in
                count += 1
                if count % 256 == 0, isCancelled() { cancelled = true; return false }
                handle(line)
                return true
            }
        }

        func collect(_ source: InsightsSource, files: [URL], countFailures: Bool = true,
                     parse: (URL, (InsightEvent) -> Void) throws -> Void) {
            var events: [InsightEvent] = []
            for file in files {
                if cancelled || isCancelled() { cancelled = true; return }
                do {
                    try parse(file) { event in
                        if let key = event.dedupeKey, !seen.insert(key).inserted { return }
                        events.append(event)
                    }
                } catch {
                    if countFailures { skipped += 1 }
                }
                if cancelled { return }
            }
            reports[source] = InsightsAggregator(timeZone: timeZone).report(source: source, events: events, now: now)
        }

        // `~/.claude/projects/*/*.jsonl`
        var claudeFiles: [URL] = []
        var rootFailed = false
        if let projects = list(claudeRoot, failed: &rootFailed) {
            for project in projects where project.isDirectory && !project.isSymbolicLink {
                var failed = false
                if let entries = list(project.url, failed: &failed) {
                    claudeFiles += entries.filter { isReadableFile($0) && $0.url.pathExtension == "jsonl" }.map(\.url)
                } else if cancelled { return nil } else if failed { skipped += 1 }
            }
        }
        if cancelled { return nil }
        collect(.claude, files: claudeFiles.sorted { $0.path < $1.path }) { url, emit in
            var parser = ClaudeInsightsParser()
            try readLines(url) { parser.consume($0) }
            if cancelled { return }
            parser.finish().forEach(emit)
        }
        if cancelled { return nil }

        // `~/.codex/sessions/**/rollout-*.jsonl`
        var codexFiles: [URL] = []
        var pending = [codexRoot]
        while let dir = pending.popLast() {
            var failed = false
            guard let entries = list(dir, failed: &failed) else {
                if cancelled { return nil }
                if failed, dir != codexRoot { skipped += 1 }
                continue
            }
            for entry in entries {
                if entry.isDirectory {
                    if !entry.isSymbolicLink { pending.append(entry.url) }
                } else if isReadableFile(entry), entry.url.pathExtension == "jsonl", entry.url.lastPathComponent.hasPrefix("rollout-") {
                    codexFiles.append(entry.url)
                }
            }
        }
        collect(.codex, files: codexFiles.sorted { $0.path < $1.path }) { url, emit in
            var parser = CodexInsightsParser()
            try readLines(url) { parser.consume($0) }
            if cancelled { return }
            parser.finish().forEach(emit)
        }
        if cancelled { return nil }

        // Only a regular `history.jsonl` is read (no link, no other file type). A missing one just means
        // Antigravity was never used.
        var geminiFiles: [URL] = []
        var geminiListFailed = false
        let geminiDir = geminiHistory.deletingLastPathComponent()
        if let entries = list(geminiDir, failed: &geminiListFailed) {
            geminiFiles = entries.filter { isReadableFile($0) && $0.url.lastPathComponent == geminiHistory.lastPathComponent }.map(\.url)
        }
        if cancelled { return nil }
        collect(.gemini, files: geminiFiles) { url, emit in
            // Held back until the whole file is read: a file that fails half-way contributes nothing.
            var pendingEvents: [InsightEvent] = []
            try readLines(url) { line in
                if let event = GeminiInsightsParser.parse(line: line) { pendingEvents.append(event) }
            }
            if cancelled { return }
            pendingEvents.forEach(emit)
        }
        if cancelled { return nil }
        return InsightsScanResult(reports: reports, generatedAt: now, skippedFiles: skipped)
    }

    private func isReadableFile(_ entry: InsightsDirectoryEntry) -> Bool {
        !entry.isDirectory && !entry.isSymbolicLink && entry.isRegularFile
    }
}
