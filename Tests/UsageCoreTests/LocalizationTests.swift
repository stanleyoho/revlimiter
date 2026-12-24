import Foundation
import Testing

@Suite struct LocalizationTests {
    private static func table(_ lang: String) throws -> [String: String] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/\(lang).lproj/Localizable.strings")
        let data = try Data(contentsOf: url)
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    /// Format specifiers sorted, so argument order may differ between languages.
    private static func specifiers(_ s: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(%|@|lld|d)")
        let ns = s as NSString
        return regex.matches(in: s, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }.sorted()
    }

    @Test func usageAlertFormatExistsInBothLanguages() throws {
        let key = "%@ · %@ at %lld%%"
        let en = try Self.table("en")
        let zh = try Self.table("zh-Hant")
        #expect(en[key] != nil)
        #expect(zh[key] == "%@・%@ 已用 %lld%%")
    }

    @Test func tablesHaveIdenticalKeys() throws {
        let en = try Self.table("en"), zh = try Self.table("zh-Hant")
        #expect(Set(en.keys) == Set(zh.keys))
        #expect(!en.isEmpty)
    }

    @Test func zhHantValuesAreNonEmpty() throws {
        for (key, value) in try Self.table("zh-Hant") {
            #expect(!value.isEmpty, "empty zh-Hant value for \(key)")
        }
    }

    @Test func formatSpecifiersMatchPerKey() throws {
        let en = try Self.table("en"), zh = try Self.table("zh-Hant")
        for (key, enValue) in en {
            let zhValue = try #require(zh[key])
            #expect(Self.specifiers(enValue) == Self.specifiers(zhValue), "specifier mismatch for \(key)")
            #expect(Self.specifiers(key) == Self.specifiers(zhValue), "key/zh specifier mismatch for \(key)")
        }
    }

    @Test func updateCheckStringKeysExistInBothLanguages() throws {
        let keys = [
            "Check for updates automatically",
            "Checks GitHub (%@) once a day for updates.",
            "Version %@",
            "dev",
            "Revlimiter %@ is available",
            "Download",
            "Hide",
            "Click to open the download page",
        ]
        for language in ["en", "zh-Hant"] {
            let table = try Self.table(language)
            for key in keys {
                #expect(table[key] != nil, "missing \(language) key: \(key)")
            }
        }
    }

    /// Every string the Insights views look up with `L("…")` / `LF("…")` exists in both languages.
    @Test func insightsStringKeysExistInBothLanguages() throws {
        let en = try Self.table("en"), zh = try Self.table("zh-Hant")
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Revlimiter")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("Insights") && $0.hasSuffix(".swift") }
        #expect(!files.isEmpty)
        let regex = try NSRegularExpression(pattern: "\\bLF?\\(\"([^\"]+)\"")
        var keys = Set<String>()
        for file in files {
            let text = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
            let ns = text as NSString
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                keys.insert(ns.substring(with: m.range(at: 1)))
            }
        }
        // Settings and the panel use implicit SwiftUI keys.
        keys.formUnion(["Insights", "Turn on Insights",
                        "Reads your Claude Code, Codex and Gemini logs on this Mac to show usage history. Nothing is uploaded or saved."])
        #expect(keys.count > 40)
        for key in keys.sorted() {
            #expect(en[key] != nil, "missing en key: \(key)")
            #expect(zh[key] != nil, "missing zh-Hant key: \(key)")
        }
    }
}
