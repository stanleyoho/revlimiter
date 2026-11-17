import Testing
import Foundation
@testable import UsageCore

@Suite struct IOTests {
    @Test func commandTimesOut() {
        let start = Date()
        #expect(throws: CommandError.timedOut) {
            try ProcessCommandRunner(timeout: 0.5).run("/bin/sleep", ["5"])
        }
        #expect(Date().timeIntervalSince(start) < 2)
    }

    @Test func largeOutputDoesNotDeadlock() throws {
        let data = try ProcessCommandRunner().run("/usr/bin/head", ["-c", "1000000", "/dev/zero"])
        #expect(data.count == 1_000_000)
    }

    @Test func nonZeroExitThrows() {
        #expect(throws: CommandError.exit(1)) {
            try ProcessCommandRunner().run("/usr/bin/false", [])
        }
    }
}
