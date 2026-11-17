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

    @Test func urlSessionClientRefusesRedirect() async throws {
        let server = try RedirectServer()
        defer { server.close() }
        let client = URLSessionHTTPClient()
        var request = URLRequest(url: server.url("/start"))
        request.setValue("secret", forHTTPHeaderField: "ChatGPT-Account-Id")
        let (_, response) = try await client.send(request)
        #expect(response.statusCode == 302)
        #expect(server.paths == ["/start"])
    }

    @Test func localhostClientRefusesRedirect() async throws {
        let server = try RedirectServer()
        defer { server.close() }
        let client = LocalhostTrustingHTTPClient()
        var request = URLRequest(url: server.url("/start"))
        request.setValue("secret", forHTTPHeaderField: "X-Codeium-Csrf-Token")
        let (_, response) = try await client.send(request)
        #expect(response.statusCode == 302)
        #expect(server.paths == ["/start"])
    }
}

/// Loopback HTTP server that answers every request with a 302 to /next and records request paths.
private final class RedirectServer: @unchecked Sendable {
    private let fd: Int32
    private let port: UInt16
    private let lock = NSLock()
    private var seen: [String] = []
    var paths: [String] { lock.withLock { seen } }

    init() throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        self.fd = fd
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        addr.sin_port = 0
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, listen(fd, 8) == 0 else { throw URLError(.cannotConnectToHost) }
        var out = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &out) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) }
        }
        port = UInt16(bigEndian: out.sin_port)
        let listener = fd
        Thread.detachNewThread { [weak self] in
            while true {
                let conn = accept(listener, nil, nil)
                if conn < 0 { return }
                var buf = [UInt8](repeating: 0, count: 4096)
                let n = read(conn, &buf, buf.count)
                if n > 0 {
                    let text = String(decoding: buf[0..<n], as: UTF8.self)
                    let parts = text.split(separator: " ", maxSplits: 2)
                    if parts.count > 1 { self?.lock.withLock { self?.seen.append(String(parts[1])) } }
                }
                let reply = "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:\(self?.port ?? 0)/next\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                _ = reply.withCString { write(conn, $0, strlen($0)) }
                Darwin.close(conn)
            }
        }
    }

    func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(port)\(path)")! }
    func close() { Darwin.close(fd) }
}
