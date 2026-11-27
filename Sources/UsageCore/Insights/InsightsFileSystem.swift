import Foundation

public struct InsightsDirectoryEntry: Equatable, Sendable {
    public var url: URL
    public var isDirectory: Bool
    public init(url: URL, isDirectory: Bool) { self.url = url; self.isDirectory = isDirectory }
}

/// The only door Insights uses to touch disk, so tests can run without real home folders.
public protocol InsightsFileSystem: Sendable {
    func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry]
    /// Calls `body` once per non-empty line. Throws if the file cannot be read.
    func forEachLine(at url: URL, _ body: (Data) -> Void) throws
}

public struct LocalInsightsFileSystem: InsightsFileSystem {
    public init() {}

    public func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        return urls.map { InsightsDirectoryEntry(url: $0, isDirectory: (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false) }
    }

    public func forEachLine(at url: URL, _ body: (Data) -> Void) throws {
        // Memory-mapped so a 50 MB log is paged in, not copied.
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            let count = raw.count
            var start = 0
            while start < count {
                let remaining = count - start
                let newline = memchr(base + start, 0x0A, remaining)
                let end = newline.map { base.distance(to: UnsafeRawPointer($0)) } ?? count
                if end > start {
                    body(Data(bytes: base + start, count: end - start))
                }
                start = end + 1
            }
        }
    }
}

/// Cheap byte search so lines that cannot matter are never JSON-parsed.
func lineContains(_ line: Data, _ needle: StaticString) -> Bool {
    line.withUnsafeBytes { hay in
        guard let h = hay.baseAddress else { return false }
        return memmem(h, hay.count, needle.utf8Start, needle.utf8CodeUnitCount) != nil
    }
}
