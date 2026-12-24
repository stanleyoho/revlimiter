import Foundation

public protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public enum CommandError: Error, Equatable, Sendable {
    case exit(Int32, String)
    case timedOut
}

/// Runs an executable and returns stdout. Throws `CommandError.exit` on non-zero exit code.
public protocol CommandRunner: Sendable {
    func run(_ executable: String, _ arguments: [String], environment: [String: String], directory: URL?) throws -> Data
}

/// Refuses every redirect so custom headers (account id, CSRF token) never reach another URL;
/// the 3xx response is returned to the caller instead.
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        session = URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// Blocking; never call on the MainActor.
public struct ProcessCommandRunner: CommandRunner {
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 10) { self.timeout = timeout }

    public func run(_ executable: String, _ arguments: [String], environment: [String: String] = [:],
                    directory: URL? = nil) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        let deadline = DispatchTime.now() + timeout
        try process.run()

        // Drain stdout concurrently so large output cannot fill the pipe and deadlock the child.
        var streams = [out, err].map { pollfd(fd: $0.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        var output = [Data(), Data()]
        var buffer = [UInt8](repeating: 0, count: 65536)
        while streams.contains(where: { $0.fd >= 0 }) && DispatchTime.now() < deadline {
            let ready = poll(&streams, 2, 25)
            if ready < 0 && errno == EINTR { continue }
            guard ready >= 0 else { break }
            for index in streams.indices where streams[index].revents != 0 {
                let count = read(streams[index].fd, &buffer, buffer.count)
                if count > 0 {
                    output[index].append(contentsOf: buffer.prefix(count))
                } else if count == 0 || errno != EINTR {
                    streams[index].fd = -1
                }
            }
        }
        if exited.wait(timeout: deadline) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut && process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 0.5)
            }
            throw CommandError.timedOut
        }
        guard streams.allSatisfy({ $0.fd < 0 }) else { throw CommandError.timedOut }
        guard process.terminationStatus == 0 else {
            throw CommandError.exit(process.terminationStatus, String(decoding: output[1], as: UTF8.self))
        }
        return output[0]
    }
}
