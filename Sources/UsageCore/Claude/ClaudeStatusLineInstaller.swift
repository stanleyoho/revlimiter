import Foundation

public struct ClaudeStatusLineInstaller {
    private let fm = FileManager.default
    private let folder: URL
    private var settings: URL { folder.appendingPathComponent("settings.json") }
    private var script: URL { folder.appendingPathComponent("revlimiter-statusline.sh") }
    private var record: URL { folder.appendingPathComponent("revlimiter-restore.json") }
    var beforeWrite: (() throws -> Void)?

    public init(home: URL) {
        folder = home.appendingPathComponent(".claude")
    }

    public enum Problem: Error {
        case missingFolder, invalidJSON, invalidStatus, unsafeFile, changed
    }

    private struct Restore: Codable {
        let original: Data?
        let wasMissing: Bool
        let installed: Data
    }

    private func attributes(_ url: URL) throws -> [FileAttributeKey: Any]? {
        do { return try fm.attributesOfItem(atPath: url.path) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        catch CocoaError.fileNoSuchFile { return nil }
    }

    private func target() throws -> URL {
        guard (try? folder.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { throw Problem.missingFolder }
        let url = settings.resolvingSymlinksInPath()
        if let info = try attributes(settings) {
            guard info[.type] as? FileAttributeType == .typeRegular || info[.type] as? FileAttributeType == .typeSymbolicLink,
                  try attributes(url)?[.type] as? FileAttributeType == .typeRegular else { throw Problem.unsafeFile }
        }
        guard url != script.resolvingSymlinksInPath(), url != record.resolvingSymlinksInPath() else { throw Problem.unsafeFile }
        return url
    }

    private func read(_ url: URL) throws -> Data? {
        guard let info = try attributes(url) else { return nil }
        guard info[.type] as? FileAttributeType == .typeRegular else { throw Problem.unsafeFile }
        return try Data(contentsOf: url)
    }

    private func createPrivateFile(_ data: Data, at url: URL) throws {
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.close()
        } catch {
            try? fm.removeItem(at: url)
            throw error
        }
    }

    private func write(_ data: Data, to url: URL, mode: Int) throws {
        let temp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try createPrivateFile(data, at: temp)
        defer { try? fm.removeItem(at: temp) }
        try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: temp.path)
        guard rename(temp.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    public func refreshScript() throws {
        let data = Data(ClaudeScript.contents.utf8)
        if try read(script) != data {
            try write(data, to: script, mode: 0o700)
        } else {
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        }
    }

    private func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''", options: .literal) + "'"
    }

    private var prefix: String { "/bin/sh " + quote(script.path) }

    private func unwrap(_ command: String?) -> String? {
        guard let command, command.utf8.starts(with: prefix.utf8) else { return nil }
        let suffix = command.utf8.dropFirst(prefix.utf8.count)
        if suffix.isEmpty { return "" }
        guard suffix.starts(with: [32, 39]), suffix.last == 39 else { return nil }
        let value = String(decoding: suffix.dropFirst(2).dropLast(), as: UTF8.self)
            .replacingOccurrences(of: "'\\''", with: "'", options: .literal)
        return suffix.elementsEqual((" " + quote(value)).utf8) ? value : nil
    }

    private func usesScript(_ command: String?) -> Bool {
        guard let command else { return false }
        return command.range(of: script.path, options: .literal) != nil ||
            command.range(of: quote(script.path), options: .literal) != nil
    }

    public var isInstalled: Bool {
        guard let url = try? target(), let data = try? read(url), let document = try? SettingsDocument(data) else { return false }
        return usesScript(document.command)
    }

    public func install() throws {
        let url = try target()
        let original = try read(url)
        let document = try SettingsDocument(original ?? Data("{}".utf8))
        if usesScript(document.command) {
            try refreshScript()
            return
        }
        let command = prefix + (document.command.map { " " + quote($0) } ?? "")
        let installed = try document.replacing(command)
        _ = try read(script)
        _ = try read(record)
        try beforeWrite?()
        guard try target() == url, try read(url) == original else { throw Problem.changed }
        if let original {
            let backup = folder.appendingPathComponent("settings.json.before-revlimiter")
            let destination = try attributes(backup) == nil ? backup :
                backup.appendingPathExtension("\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString)")
            try createPrivateFile(original, at: destination)
        }
        try refreshScript()
        let restore = Restore(original: original, wasMissing: original == nil, installed: installed)
        try write(JSONEncoder().encode(restore), to: record, mode: 0o600)
        try commit(installed, url: url, expected: original)
    }

    private func commit(_ data: Data?, url: URL, expected: Data?) throws {
        let mode = try attributes(url)?[.posixPermissions] as? Int ?? 0o600
        guard try target() == url, try read(url) == expected else { throw Problem.changed }
        if let data { try write(data, to: url, mode: mode) }
        else { try fm.removeItem(at: url) }
    }

    public func restore() throws {
        let url = try target()
        guard let current = try read(url) else { throw Problem.changed }
        let document = try SettingsDocument(current)
        guard let original = unwrap(document.command) else { throw Problem.changed }
        let saved = try read(record).flatMap { try? JSONDecoder().decode(Restore.self, from: $0) }
        let restored: Data?
        if let saved, current == saved.installed, saved.wasMissing && saved.original == nil {
            restored = nil
        } else if let saved, current == saved.installed, !saved.wasMissing,
                  let bytes = saved.original, (try? SettingsDocument(bytes)) != nil {
            restored = bytes
        } else {
            restored = try document.replacing(document.command == prefix ? nil : original)
        }
        let restoredCommand = try restored.flatMap { try SettingsDocument($0).command }
        _ = try read(script)
        try beforeWrite?()
        try commit(restored, url: url, expected: current)
        if !usesScript(restoredCommand), try attributes(script) != nil { try fm.removeItem(at: script) }
        if try attributes(record) != nil { try fm.removeItem(at: record) }
    }
}

struct SettingsDocument {
    typealias Problem = ClaudeStatusLineInstaller.Problem
    let data: Data
    let object: NSDictionary
    let command: String?
    let section: Range<Int>?
    let value: Range<Int>?

    init(_ data: Data) throws {
        guard !data.contains(0),
              let object = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              String(data: data, encoding: .utf8) != nil else { throw Problem.invalidJSON }
        self.data = data
        self.object = object
        section = try Self.member("statusLine", in: data, within: 0..<data.count)
        if let section {
            guard let status = object["statusLine"] as? [String: Any], status["type"] as? String == "command",
                  let text = status["command"] as? String,
                  let range = try Self.member("command", in: data, within: section),
                  data[range.lowerBound] == 34 else { throw Problem.invalidStatus }
            command = text
            value = range
        } else {
            guard object["statusLine"] == nil else { throw Problem.invalidStatus }
            command = nil
            value = nil
        }
    }

    private static func member(_ key: String, in data: Data, within range: Range<Int>) throws -> Range<Int>? {
        var depth = 0
        var index = range.lowerBound
        var found: Range<Int>?
        func skipSpace() {
            while index < range.upperBound && [9, 10, 13, 32].contains(data[index]) { index += 1 }
        }
        func skipString() {
            index += 1
            while index < range.upperBound {
                let byte = data[index]
                index += 1
                if byte == 34 { break }
                if byte == 92 { index += 1 }
            }
        }
        while index < range.upperBound {
            let start = index
            switch data[index] {
            case 44:
                index += 1
                skipSpace()
                guard index < range.upperBound, data[index] != 125, data[index] != 93 else { throw Problem.invalidJSON }
                continue
            case 123, 91: depth += 1
            case 125, 93: depth -= 1
            case 34:
                skipString()
                let end = index
                skipSpace()
                guard depth == 1, index < range.upperBound, data[index] == 58,
                      try JSONDecoder().decode(String.self, from: data[start..<end]) == key else { continue }
                guard found == nil else { throw Problem.invalidStatus }
                index += 1
                skipSpace()
                let begin = index
                if index < range.upperBound, data[index] == 34 {
                    skipString()
                } else if index < range.upperBound, data[index] == 123 {
                    var nesting = 1
                    index += 1
                    while nesting > 0 && index < range.upperBound {
                        if data[index] == 34 { skipString(); continue }
                        if data[index] == 123 { nesting += 1 }
                        if data[index] == 125 { nesting -= 1 }
                        index += 1
                    }
                } else { throw Problem.invalidStatus }
                found = begin..<index
                continue
            default: break
            }
            index += 1
        }
        return found
    }

    func replacing(_ newCommand: String?) throws -> Data {
        var result = data
        if let newCommand {
            let encoded = try JSONEncoder().encode(newCommand)
            if let value {
                result.replaceSubrange(value, with: encoded)
            } else {
                guard let end = data.lastIndex(of: 125) else { throw Problem.invalidJSON }
                let insertion = (object.count == 0 ? "" : ",") + #""statusLine":{"type":"command","command":"# + String(decoding: encoded, as: UTF8.self) + "}"
                result.insert(contentsOf: insertion.utf8, at: end)
            }
        } else if let section {
            guard let colon = data[..<section.lowerBound].lastIndex(of: 58),
                  let quote = data[..<colon].lastIndex(of: 34),
                  let start = data[..<quote].lastIndex(of: 34) else { throw Problem.invalidJSON }
            let left = data[..<start].lastIndex { ![9, 10, 13, 32].contains($0) }
            let right = data[section.upperBound...].firstIndex { ![9, 10, 13, 32].contains($0) }
            if let left, data[left] == 44 { result.removeSubrange(left..<section.upperBound) }
            else if let right, data[right] == 44 { result.removeSubrange(start...right) }
            else { result.removeSubrange(start..<section.upperBound) }
        }
        try validateReplacement(result, command: newCommand)
        return result
    }

    func validateReplacement(_ result: Data, command newCommand: String?) throws {
        let parsed = try SettingsDocument(result)
        guard parsed.command == newCommand,
              let expected = object.mutableCopy() as? NSMutableDictionary else { throw Problem.invalidJSON }
        if let newCommand {
            let status = (object["statusLine"] as? NSDictionary)?.mutableCopy() as? NSMutableDictionary ?? NSMutableDictionary()
            status["type"] = "command" as NSString
            status["command"] = newCommand as NSString
            expected["statusLine"] = status
        } else {
            expected.removeObject(forKey: "statusLine")
        }
        guard expected.isEqual(parsed.object) else { throw Problem.invalidJSON }
    }
}
