import Foundation

public struct ClaudeProvider: UsageProvider {
    public let id = ProviderID.claude
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private struct Sample: Decodable {
        let v: Int
        let sampled_at: Double
        let rate_limits: Windows
    }

    private struct Windows: Decodable {
        let five: Window?
        let week: Window?

        enum CodingKeys: String, CodingKey { case five = "five_hour", week = "seven_day" }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            five = try? values.decode(Window.self, forKey: .five)
            week = try? values.decode(Window.self, forKey: .week)
        }
    }

    private struct Window: Decodable {
        let used_percentage: Double
        let resets_at: Double

        func valid(now: Double, duration: Int) -> Bool {
            (0...100).contains(used_percentage) && resets_at > 0 && resets_at <= now + Double(duration) + 3600
        }
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        let fm = FileManager.default
        guard (try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]))?.isSymbolicLink == false,
              let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { throw .notSetUp }
        try? Data().write(to: directory.appendingPathComponent("active"), options: .atomic)
        var five: [Window] = []
        var week: [Window] = []
        var latest: Double?
        let seconds = now.timeIntervalSince1970
        for file in files {
            let name = file.lastPathComponent
            let temporary = name.wholeMatch(of: /^\.[A-Za-z0-9-]+\.[0-9]+$/) != nil
            guard temporary || name.wholeMatch(of: /^[A-Za-z0-9-]+\.json$/) != nil,
                  let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey]),
                  info.isRegularFile == true, info.isSymbolicLink == false else { continue }
            if let date = info.contentModificationDate, now.timeIntervalSince(date) > (temporary ? 3600 : 691200) {
                try? fm.removeItem(at: file)
                continue
            }
            guard !temporary, let size = info.fileSize, size <= 65536,
                  let data = try? Data(contentsOf: file), data.count <= 65536,
                  let sample = try? JSONDecoder().decode(Sample.self, from: data),
                  sample.v == 1, sample.sampled_at > 0, sample.sampled_at <= seconds + 60 else { continue }
            let count = five.count + week.count
            if let value = sample.rate_limits.five, value.valid(now: seconds, duration: 18000) { five.append(value) }
            if let value = sample.rate_limits.week, value.valid(now: seconds, duration: 604800) { week.append(value) }
            if five.count + week.count > count { latest = max(latest ?? 0, sample.sampled_at) }
        }
        guard let latest else { throw .notSetUp }
        var limits: [UsageLimit] = []
        func append(_ values: [Window], key: String, label: String, group: LimitGroup, duration: Int) {
            guard let end = values.map(\.resets_at).max(),
                  let winner = values.filter({ end - $0.resets_at <= 60 }).max(by: { $0.used_percentage < $1.used_percentage })
            else { return }
            limits.append(UsageLimit(id: key, label: label, group: group, percentUsed: winner.used_percentage,
                                     resetsAt: Date(timeIntervalSince1970: winner.resets_at), windowSeconds: duration))
        }
        append(five, key: "five_hour", label: String(localized: "5-hour"), group: .session, duration: 18000)
        append(week, key: "seven_day", label: String(localized: "Weekly"), group: .weekly, duration: 604800)
        return ProviderSnapshot(provider: id, planBadge: nil, limits: limits, fetchedAt: Date(timeIntervalSince1970: latest), note: nil)
    }
}
