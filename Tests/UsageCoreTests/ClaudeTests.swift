import Foundation
import Testing
@testable import UsageCore

private func commandSettings(_ command: String) throws -> Data {
    try JSONEncoder().encode(["statusLine": ["type": "command", "command": command]])
}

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

private final class PausedProvider: UsageProvider {
    let id = ProviderID.claude
    let started: AsyncStream<Void>.Continuation
    let release: AsyncStream<Void>
    let finished: AsyncStream<Void>.Continuation

    init(started: AsyncStream<Void>.Continuation, release: AsyncStream<Void>, finished: AsyncStream<Void>.Continuation) {
        self.started = started
        self.release = release
        self.finished = finished
    }

    func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        started.yield()
        for await _ in release {}
        return ProviderSnapshot(provider: id, planBadge: nil, limits: [], fetchedAt: now, note: nil)
    }

    deinit { finished.finish() }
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
        let started = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let finished = AsyncStream<Void>.makeStream()
        var poller: ProviderPoller? = ProviderPoller(providers: [
            PausedProvider(started: started.continuation, release: release.stream, finished: finished.continuation)
        ], store: store)
        poller?.start()
        for await _ in started.stream { break }
        poller?.stop()
        poller = nil
        store.remove(.claude)
        try box.provider.removeUsageDirectory()
        release.continuation.finish()
        for await _ in finished.stream {}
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
    }

    @Test(arguments: ["valid", "missing", "expired", "directory", "empty", "bad", "../"])
    func shell(_ kind: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let command = "printf '%s' 'a b $HOME' \"中文 $HOME\"\ncat\nexit 3"
        try commandSettings(command).write(to: box.file)
        try box.installer.install()
        let fm = FileManager.default
        let marker = box.usage.appendingPathComponent("active")
        try Data().write(to: marker)
        if kind == "expired" { try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-90000)], ofItemAtPath: marker.path) }
        if kind == "directory" { try fm.removeItem(at: box.usage) }
        let transcript: URL = kind == "missing" ? box.home.appendingPathComponent("none") : box.file
        let session = kind == "../" ? kind : "a-1"
        let path = String(decoding: try JSONEncoder().encode(transcript.path), as: UTF8.self)
        var input = Data(#"{"session_id":"\#(session)","transcript_path":\#(path),"rate_limits":{"five_hour":{"used_percentage":41.2,"resets_at":1798000000}}}"#.utf8) + Data("\n\n".utf8)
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

extension ClaudeTests {
    @Test func outerWrapper() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let original = "printf '%s' 'original status'; exit 7"
        let input = Data("sample".utf8)
        let baseline = try box.run(original, input: input)
        func verify() throws {
            let actual = try box.run(box.command(), input: input)
            #expect(actual.0 == baseline.0)
            #expect(actual.1 == baseline.1)
        }
        try commandSettings(original).write(to: box.file)
        try box.installer.install()
        try verify()
        let wrapped = try commandSettings("env " + box.command())
        try wrapped.write(to: box.file)
        try verify()
        let record = box.folder.appendingPathComponent("revlimiter-restore.json")
        let saved = try Data(contentsOf: record)
        for step in ["restore", "install", "restore"] {
            if step == "install" { try box.installer.install() }
            else { #expect(throws: ClaudeStatusLineInstaller.Problem.changed) { try box.installer.restore() } }
            #expect(box.installer.isInstalled)
            #expect(try Data(contentsOf: box.file) == wrapped)
            #expect(try Data(contentsOf: record) == saved)
            #expect(FileManager.default.fileExists(atPath: box.script.path))
            try verify()
        }
    }

    @Test func restoredScriptStillUsed() throws {
        let box = try Sandbox()
        defer { box.clean() }
        try box.installer.install()
        let command = try box.command()
        let updated = command + " 'env " + command.replacingOccurrences(of: "'", with: "'\\''") + "'"
        try commandSettings(updated).write(to: box.file)
        try box.installer.restore()
        #expect(try box.command() == "env " + command)
        #expect(FileManager.default.fileExists(atPath: box.script.path))
        #expect(try box.run(box.command(), input: Data()).1 == 0)
    }

    @Test(arguments: ["\u{301}=hello\nprintf ok", "printf '%s' '\u{301}'"])
    func combining(_ command: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let data = try commandSettings(command)
        try data.write(to: box.file)
        try box.installer.install()
        let actual = try box.run(box.command(), input: Data())
        let expected = try box.run(command, input: Data())
        #expect(actual.0.utf8.elementsEqual(expected.0.utf8))
        #expect(actual.1 == expected.1)
        try FileManager.default.removeItem(at: box.folder.appendingPathComponent("revlimiter-restore.json"))
        try box.installer.restore()
        #expect(try box.command().utf8.elementsEqual(command.utf8))
    }

    @Test func editedInnerCommand() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let initial = #"{"statusLine":{"type":"command","command":"echo one"}}"#
        try Data(initial.utf8).write(to: box.file)
        try box.installer.install()
        let current = try String(contentsOf: box.file, encoding: .utf8)
        try Data(current.replacingOccurrences(of: "echo one", with: "echo two").utf8).write(to: box.file)
        try box.installer.restore()
        #expect(try box.command() == "echo two")
    }

    @Test(arguments: ["install", "restore", "missing", "script", "record"])
    func linkedFolder(_ mode: String) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let fm = FileManager.default
        let target = box.home.appendingPathComponent("shared")
        try fm.moveItem(at: box.folder, to: target)
        try fm.createSymbolicLink(at: box.folder, withDestinationURL: target)
        if mode == "missing" {
            try fm.removeItem(at: target)
            #expect(throws: ClaudeStatusLineInstaller.Problem.missingFolder) { try box.installer.install() }
            return
        }
        let bytes = Data("{\r\n  \"other\": true\r\n}".utf8)
        if mode == "script" || mode == "record" {
            let forbidden = mode == "script" ? box.script : box.folder.appendingPathComponent("revlimiter-restore.json")
            try bytes.write(to: forbidden)
            try fm.createSymbolicLink(at: box.file, withDestinationURL: forbidden)
            #expect(throws: ClaudeStatusLineInstaller.Problem.unsafeFile) { try box.installer.install() }
            #expect(try Data(contentsOf: forbidden) == bytes)
            return
        }
        try bytes.write(to: box.file)
        try box.installer.install()
        #expect(box.installer.isInstalled)
        #expect(try fm.destinationOfSymbolicLink(atPath: box.folder.path) == target.path)
        if mode == "restore" {
            try box.installer.restore()
            #expect(try Data(contentsOf: box.file) == bytes)
            #expect(try fm.destinationOfSymbolicLink(atPath: box.folder.path) == target.path)
        }
    }

    @Test func removalDenied() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let parent = box.usage.deletingLastPathComponent()
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: parent.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: parent.path) }
        #expect(throws: (any Error).self) { try box.provider.removeUsageDirectory() }
        #expect(fm.fileExists(atPath: box.usage.path))
    }

    @Test func persistentRemovalFailure() throws {
        let box = try Sandbox()
        defer { box.clean() }
        let file = box.usage.appendingPathComponent("locked")
        try Data("keep".utf8).write(to: file)
        let descriptor = open(file.path, O_RDONLY)
        try #require(descriptor >= 0)
        defer { close(descriptor) }
        try #require(fchflags(descriptor, UInt32(UF_IMMUTABLE)) == 0)
        defer { #expect(fchflags(descriptor, 0) == 0) }
        let start = ContinuousClock.now
        #expect(throws: (any Error).self) { try box.provider.removeUsageDirectory() }
        let elapsed = start.duration(to: .now)
        #expect(elapsed >= .milliseconds(950))
        #expect(elapsed < .seconds(10))
    }

    @Test func concurrentRemoval() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        let fm = FileManager.default
        for _ in 0..<100 {
            try fm.createDirectory(at: box.usage, withIntermediateDirectories: true)
            let marker = box.usage.appendingPathComponent("active")
            let ready = AsyncStream<Void>.makeStream()
            let writer = Task.detached {
                defer { ready.continuation.finish() }
                while !Task.isCancelled {
                    do { try Data().write(to: marker, options: .atomic) }
                    catch { return }
                    ready.continuation.yield()
                }
            }
            defer { writer.cancel() }
            for await _ in ready.stream { break }
            try box.provider.removeUsageDirectory()
            writer.cancel()
            await writer.value
            #expect(!fm.fileExists(atPath: box.usage.path))
            #expect(try fm.contentsOfDirectory(atPath: box.usage.deletingLastPathComponent().path).isEmpty)
        }
        try box.provider.removeUsageDirectory()
    }
}

extension ClaudeTests {
    @Test func safeMarker() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        let marker = box.usage.appendingPathComponent("active")
        let fm = FileManager.default
        let original = Data("keep".utf8)
        try original.write(to: box.file)
        try fm.setAttributes([.modificationDate: box.now], ofItemAtPath: box.file.path)
        try fm.createSymbolicLink(at: marker, withDestinationURL: box.file)
        await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
        #expect(try fm.destinationOfSymbolicLink(atPath: marker.path) == box.file.path)
        #expect(try Data(contentsOf: box.file) == original)
        #expect(try fm.attributesOfItem(atPath: box.file.path)[.modificationDate] as? Date == box.now)
        try fm.removeItem(at: marker)
        await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: marker.path)
        let start = Date().addingTimeInterval(-1)
        await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
        let updated = try #require(fm.attributesOfItem(atPath: marker.path)[.modificationDate] as? Date)
        #expect(updated >= start)
    }
}

extension ClaudeTests {
    private struct Record: Codable {
        var original: String?
        var wasMissing: Bool?
        let installed: String
    }

    private func verifyDamagedRecord(_ damage: (inout Record) -> Void) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let command = "printf '%s' 'original'"
        let settings = Data(#"{"other":{"keep":73},"statusLine":{"type":"command","command":"printf '%s' 'original'","padding":2}}"#.utf8)
        try settings.write(to: box.file)
        try box.installer.install()
        let record = box.folder.appendingPathComponent("revlimiter-restore.json")
        var object = try JSONDecoder().decode(Record.self, from: Data(contentsOf: record))
        damage(&object)
        try JSONEncoder().encode(object).write(to: record)
        try box.installer.restore()
        #expect(FileManager.default.fileExists(atPath: box.file.path))
        let result = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: box.file)) as? NSDictionary)
        let expected = try #require(JSONSerialization.jsonObject(with: settings) as? NSDictionary)
        #expect(expected.isEqual(result))
        #expect(try box.command() == command)
    }

    @Test func missingOriginal() throws {
        try verifyDamagedRecord { $0.original = nil }
    }

    @Test func missingAbsenceFlag() throws {
        try verifyDamagedRecord { object in
            object.wasMissing = nil
            object.original = Data("{}".utf8).base64EncodedString()
        }
    }

    @Test func invalidOriginalJSON() throws {
        try verifyDamagedRecord { $0.original = Data("{".utf8).base64EncodedString() }
    }

    @Test func stableResetAcrossWinners() async throws {
        let box = try Sandbox()
        defer { box.clean() }
        var tracker = ThresholdTracker()
        var notifications = 0
        for (early, late) in [("85", "70"), ("70", "93")] {
            try box.write("early", early, reset: 100)
            try box.write("late", late, reset: 120)
            let snapshot = try await box.provider.fetch(now: box.now)
            #expect(snapshot.limits.map(\.resetsAt) == [box.now.addingTimeInterval(120)])
            #expect(snapshot.limits.map(\.percentUsed) == [early == "85" ? 85 : 93])
            notifications += tracker.alerts(for: snapshot, thresholds: [80], now: box.now).count
        }
        #expect(notifications == 1)
    }
}

extension ClaudeTests {
    @Test(arguments: [false, true])
    func mixedSettingsRoundTrip(_ existing: Bool) throws {
        let box = try Sandbox()
        defer { box.clean() }
        let status = existing ? #","statusLine":{"type":"command","command":"echo ok","padding":2}"# : ""
        let original = Data(#"{ "other": {"items":[true,1,1.0,9007199254740993,null,{},"中文"]}\#(status) }"#.utf8)
        try original.write(to: box.file)
        try box.installer.install()
        let installed = try SettingsDocument(Data(contentsOf: box.file))
        #expect(installed.command != nil)
        #expect((installed.object["statusLine"] as? NSDictionary)?["padding"] as? Int == (existing ? 2 : nil))
        try box.installer.restore()
        #expect(try Data(contentsOf: box.file) == original)
    }

    @Test func rejectsChangedPadding() throws {
        let document = try SettingsDocument(Data(#"{"statusLine":{"type":"command","command":"old","padding":2}}"#.utf8))
        let changed = Data(#"{"statusLine":{"type":"command","command":"new","padding":3}}"#.utf8)
        #expect(throws: ClaudeStatusLineInstaller.Problem.invalidJSON) {
            try document.validateReplacement(changed, command: "new")
        }
    }

    @Test func rejectsWrongCommand() throws {
        let document = try SettingsDocument(Data("{}".utf8))
        let changed = try commandSettings("wrong")
        #expect(throws: ClaudeStatusLineInstaller.Problem.invalidJSON) {
            try document.validateReplacement(changed, command: "new")
        }
    }

    @Test func rejectsChangedTopLevelValue() throws {
        let document = try SettingsDocument(Data(#"{"other":1,"statusLine":{"type":"command","command":"old"}}"#.utf8))
        let changed = Data(#"{"other":2,"statusLine":{"type":"command","command":"new"}}"#.utf8)
        #expect(throws: ClaudeStatusLineInstaller.Problem.invalidJSON) {
            try document.validateReplacement(changed, command: "new")
        }
    }
}
