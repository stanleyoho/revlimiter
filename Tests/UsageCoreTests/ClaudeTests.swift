import Foundation
import Testing
@testable import UsageCore

private struct Sandbox {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var folder: URL { home.appendingPathComponent(".claude") }
    var file: URL { folder.appendingPathComponent("settings.json") }
    var script: URL { folder.appendingPathComponent("revlimiter-statusline.sh") }
    var usage: URL { home.appendingPathComponent("Library/Application Support/Revlimiter/claude-usage") }
    var installer: ClaudeStatusLineInstaller { ClaudeStatusLineInstaller(home: home) }
    var provider: ClaudeProvider { ClaudeProvider(directory: usage) }
    let now = Date(timeIntervalSince1970: 1798000000)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: usage, withIntermediateDirectories: true)
    }

    func clean() { try? FileManager.default.removeItem(at: home) }

    func write(_ name: String, _ value: String, reset: Int = 100, age: Int = 0, week: Bool = false, version: Int = 1) throws {
        let weekly = week ? #","seven_day":{"used_percentage":23,"resets_at":1798000500}"# : ""
        let json = """
        {"v":\(version),"sampled_at":\(1798000000-age),"rate_limits":{"five_hour":{"used_percentage":\(value),"resets_at":\(1798000000+reset)}\(weekly)}}
        """
        let url = usage.appendingPathComponent(name + ".json")
        try Data(json.utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
    }

    func command() throws -> String {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        let status = object?["statusLine"] as? [String: Any]
        return try #require(status?["command"] as? String)
    }

    func run(_ command: String, input: Data) throws -> (String, Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin", "CFFIXED_USER_HOME": home.path]
        let output = Pipe()
        let pipe = Pipe()
        process.standardInput = pipe
        process.standardOutput = output
        try process.run()
        pipe.fileHandleForWriting.write(input)
        try pipe.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (String(decoding: data, as: UTF8.self), process.terminationStatus)
    }
}

struct ClaudeTests {
    @Test(arguments: [0, 30, 60, 90])
    func period(_ gap: Int) async throws {
        let box = try Sandbox()
        defer { box.clean() }
        try box.write("old", "80", age: 50)
        try box.write("new", "30", reset: 100 + gap)
        let snapshot = try await box.provider.fetch(now: box.now)
        #expect(snapshot.limits.map(\.percentUsed) == [gap <= 60 ? 80 : 30])
        #expect(snapshot.fetchedAt == box.now)
        #expect(snapshot.limits.map(\.id) == ["five_hour"])
    }

    @Test(arguments: ["-1", "101", "\"23\"", "true", "null", "missing", "string", "late"])
    func invalidWindow(_ input: String) async throws {
        let box = try Sandbox()
        defer { box.clean() }
        let file = box.usage.appendingPathComponent("one.json")
        try box.write("one", ["missing", "string", "late"].contains(input) ? "12" : input, reset: input == "late" ? 21601 : 100, week: true)
        if input == "missing" || input == "string" {
            let data = try String(contentsOf: file, encoding: .utf8)
            try Data(data.replacingOccurrences(of: #","resets_at":1798000100"#, with: input == "missing" ? "" : #","resets_at":"1798000100""#).utf8).write(to: file)
        }
        let result = try await box.provider.fetch(now: box.now)
        #expect(result.limits.map(\.id) == ["seven_day"])
    }

    @Test(arguments: ["future", "version", "broken", "symlink", "directory", "large"])
    func invalidFile(_ kind: String) async throws {
        let box = try Sandbox()
        defer { box.clean() }
        try box.write("good", "20")
        try box.write("bad", "99", age: kind == "future" ? -61 : 0, version: kind == "version" ? 2 : 1)
        let url = box.usage.appendingPathComponent("bad.json")
        let fm = FileManager.default
        switch kind {
        case "broken": try Data("{".utf8).write(to: url)
        case "symlink":
            try fm.moveItem(at: url, to: box.file)
            try fm.createSymbolicLink(at: url, withDestinationURL: box.file)
        case "directory":
            try fm.removeItem(at: url)
            try fm.createDirectory(at: url, withIntermediateDirectories: false)
        case "large": try (Data(contentsOf: url) + Data(repeating: 32, count: 65536)).write(to: url)
        default: break
        }
        let snapshot = try await box.provider.fetch(now: box.now)
        #expect(snapshot.limits.map(\.percentUsed) == [20])
    }

    @Test(arguments: [29, 31])
    func freshness(_ minutes: Int) async throws {
        let box = try Sandbox()
        defer { box.clean() }
        try box.write("one", "99", reset: -1, age: minutes * 60)
        let snapshot = try await box.provider.fetch(now: box.now)
        #expect(ProviderState(snapshot: snapshot, lastSuccess: snapshot.fetchedAt).isStale(now: box.now) == (minutes == 31))
        #expect(DisplayModel.effectivePercent(snapshot.limits[0], now: box.now) == 0)
        var tracker = ThresholdTracker()
        #expect(tracker.alerts(for: snapshot, thresholds: [80], now: box.now).isEmpty)
    }

    @MainActor @Test func disabled() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        let store = UsageStore()
        let poller = ProviderPoller(providers: [box.provider], store: store)
        poller.start()
        await Task.yield()
        poller.stop()
        store.remove(.claude)
        try FileManager.default.removeItem(at: box.usage)
        await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
        #expect(!FileManager.default.fileExists(atPath: box.usage.path))
        #expect(store.states[.claude] == nil)
        let hidden = DisplayModel.hiddenProviders([.codex, .antigravity], claudeEnabled: false)
        #expect(DisplayModel.allHidden(hidden))
        #expect(DisplayModel.showsGlyph(showUsage: true, hidden: hidden))
    }

    @Test(arguments: ["  ", "    ", "", "\r\n", "no-newline", "escaped", "key", "nested"])
    func roundTrip(_ style: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let key = style == "key" ? #"sta\u0074usLine"# : "statusLine"
        let value = style == "escaped" ? #"\u4e2d\/"# : "echo test"
        let separator = style == "" ? "" : style == "\r\n" ? "\r\n" : "\n"
        let indent = style.hasPrefix(" ") ? style : ""
        let original = #"{"other":{"statusLine":{"command":"nested"}},"text":"\"statusLine\"","#
            + separator + indent + "\"\(key)\":{\"padding\":2,\"type\":\"command\",\"command\":\"\(value)\",\"refreshInterval\":3}}"
            + (style == "no-newline" ? "" : separator)
        try Data(original.utf8).write(to: box.file)
        try box.installer.install()
        let installed = try Data(contentsOf: box.file)
        let token = String(decoding: try JSONEncoder().encode(box.command()), as: UTF8.self)
        #expect(String(decoding: installed, as: UTF8.self) == original.replacingOccurrences(of: "\"\(value)\"", with: token))
        try box.installer.install()
        #expect(try Data(contentsOf: box.file) == installed)
        try box.installer.restore()
        #expect(try Data(contentsOf: box.file) == Data(original.utf8))
    }

    @Test(arguments: ["{}", "{\"other\":1}", "absent"])
    func insertion(_ text: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        if text != "absent" { try Data(text.utf8).write(to: box.file) }
        try box.installer.install()
        #expect(box.installer.isInstalled)
        try box.installer.restore()
        #expect((try? Data(contentsOf: box.file)) == (text == "absent" ? nil : Data(text.utf8)))
    }

    @Test func concurrentChange() throws {
        let box = try Sandbox()
        defer { box.clean() }
        try Data("{}".utf8).write(to: box.file)
        var installer = box.installer
        installer.beforeWrite = { try Data("{\"other\":1}".utf8).write(to: box.file) }
        #expect(throws: (any Error).self) { try installer.install() }
        #expect(try String(contentsOf: box.file, encoding: .utf8) == "{\"other\":1}")
    }

    @Test func changedSettings() throws {
        let box = try Sandbox()
        defer { box.clean() }
        try Data(#"{"other":1}"#.utf8).write(to: box.file)
        try box.installer.install()
        let installed = try String(contentsOf: box.file, encoding: .utf8)
        try Data(installed.replacingOccurrences(of: "other", with: "new").utf8).write(to: box.file)
        try box.installer.restore()
        #expect(try String(contentsOf: box.file, encoding: .utf8) == #"{"new":1}"#)
        try box.installer.install()
        let wrapped = try String(contentsOf: box.file, encoding: .utf8).replacingOccurrences(of: "bin", with: "other")
        try Data(wrapped.utf8).write(to: box.file)
        #expect(throws: (any Error).self) { try box.installer.restore() }
        #expect(try Data(contentsOf: box.file) == Data(wrapped.utf8))
        #expect(FileManager.default.fileExists(atPath: box.script.path))
    }

    @Test(arguments: ["valid", "missing", "expired", "directory", "empty", "bad", "../"])
    func shell(_ kind: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let command = "printf '%s' 'a b $HOME' \"中文 $HOME\"\ncat\nexit 3"
        try JSONSerialization.data(withJSONObject: ["statusLine": ["type": "command", "command": command]]).write(to: box.file)
        try box.installer.install()
        let fm = FileManager.default
        let marker = box.usage.appendingPathComponent("active")
        try Data().write(to: marker)
        if kind == "expired" { try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-90000)], ofItemAtPath: marker.path) }
        if kind == "directory" { try fm.removeItem(at: box.usage) }
        let transcript: URL = kind == "missing" ? box.home.appendingPathComponent("none") : box.file
        var input = try JSONSerialization.data(withJSONObject: ["session_id": (kind == "../" ? kind : "a-1") as String, "transcript_path": transcript.path,
                                                               "rate_limits": ["five_hour": ["used_percentage": 41.2, "resets_at": 1798000000]]] as [String: Any]) + Data("\n\n".utf8)
        if kind == "empty" { input = Data() }
        if kind == "bad" { input = Data("bad".utf8) }
        let result = try box.run(box.command(), input: input)
        let expected = try box.run(command, input: input)
        #expect(result.0 == expected.0)
        #expect(result.1 == 3)
        let files = (try? fm.contentsOfDirectory(atPath: box.usage.path)) ?? []
        #expect(files.filter { $0 != "active" } == (kind == "valid" ? ["a-1.json"] : []))
    }
}

extension ClaudeTests {
    @Test(arguments: ["{", "[]", #"{"statusLine":{},"statusLine":{}}"#, #"{"statusLine":{"type":"other","command":"x"}}"#, #"{"statusLine":{"type":"command","command":2}}"#])
    func refusesInvalidSettings(_ text: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        try Data(text.utf8).write(to: box.file)
        #expect(throws: (any Error).self) { try box.installer.install() }
        #expect(try Data(contentsOf: box.file) == Data(text.utf8))
        #expect(!FileManager.default.fileExists(atPath: box.script.path))
    }

    @Test func linkedSettings() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let fm = FileManager.default
        let target = box.home.appendingPathComponent("shared")
        try fm.createSymbolicLink(at: box.file, withDestinationURL: target)
        #expect(throws: (any Error).self) { try box.installer.install() }
        let data = Data(#"{"statusLine":{"type":"command","command":"echo 'hello'"}}"#.utf8)
        try data.write(to: target)
        try fm.setAttributes([.posixPermissions: 0o640], ofItemAtPath: target.path)
        try box.installer.install()
        #expect(try fm.attributesOfItem(atPath: target.path)[.posixPermissions] as? Int == 0o640)
        #expect(try fm.attributesOfItem(atPath: box.script.path)[.posixPermissions] as? Int == 0o700)
        try fm.removeItem(at: box.folder.appendingPathComponent("revlimiter-restore.json"))
        try box.installer.restore()
        #expect(try box.command() == "echo 'hello'")
        #expect(try fm.destinationOfSymbolicLink(atPath: box.file.path) == target.path)
    }

    @Test func cleanup() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        let fm = FileManager.default
        for (name, age) in [("stale.json", 700000), (".id.12", 3601), (".id.23", 3500), ("my_file.json", 720000)] {
            let url = box.usage.appendingPathComponent(name)
            try Data().write(to: url)
            try fm.setAttributes([.modificationDate: box.now.addingTimeInterval(-Double(age))], ofItemAtPath: url.path)
        }
        await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
        #expect(try Set(fm.contentsOfDirectory(atPath: box.usage.path)) == ["active", ".id.23", "my_file.json"])
    }
}

extension ClaudeTests {
    @Test func weeklyAndSession() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        try box.write("both", "41.2", week: true)
        let snapshot = try await box.provider.fetch(now: box.now)
        #expect(snapshot.limits.map(\.percentUsed) == [41.2, 23])
        #expect(snapshot.limits.map(\.windowSeconds) == [18000, 604800])
        #expect(snapshot.limits.map(\.group) == [.session, .weekly])
        #expect(snapshot.planBadge == nil)
        #expect(BackoffPolicy.baseInterval(for: .claude) == 30)
        let cache = SnapshotFile(url: box.file)
        try cache.save([.claude: snapshot], nextAttempts: [.claude: box.now])
        #expect(cache.load().isEmpty)
        #expect(cache.loadNextAttempts().isEmpty)
        #expect(!(try String(contentsOf: box.file, encoding: .utf8)).contains("claude"))
    }

    @Test(arguments: ["folder", "settings", "script", "dangling"])
    func unsafeLocation(_ kind: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let fm = FileManager.default
        switch kind {
        case "folder": try fm.removeItem(at: box.folder)
        case "settings": try fm.createDirectory(at: box.file, withIntermediateDirectories: false)
        case "script": try fm.createDirectory(at: box.script, withIntermediateDirectories: false)
        default: try fm.createSymbolicLink(at: box.script, withDestinationURL: box.home.appendingPathComponent("missing"))
        }
        #expect(throws: (any Error).self) { try box.installer.install() }
        #expect((try? fm.contentsOfDirectory(atPath: box.folder.path))?.count ?? 0 == (kind == "folder" ? 0 : 1))
    }

    @Test func unrelatedEditWithOriginalCommand() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let original = #"{"statusLine":{"type":"command","command":"echo ok"},"user":1}"#
        try Data(original.utf8).write(to: box.file)
        try box.installer.install()
        let edited = try String(contentsOf: box.file, encoding: .utf8).replacingOccurrences(of: "user", with: "other")
        try Data(edited.utf8).write(to: box.file)
        try box.installer.restore()
        #expect(try box.command() == "echo ok")
        #expect(try String(contentsOf: box.file, encoding: .utf8).contains(#""other":1"#))
    }
}
