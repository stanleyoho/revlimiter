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
}
