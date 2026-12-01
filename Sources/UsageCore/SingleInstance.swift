import Darwin
import Foundation

public final class SingleInstanceLock {
    public static let reopenNotification = Notification.Name("io.github.stanleyoho.revlimiter.reopen")

    public enum Acquisition {
        case acquired(SingleInstanceLock)
        case heldByAnother
        case unavailable
    }

    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }

    public static func acquire(at url: URL) -> Acquisition {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
        } catch {
            return .unavailable
        }

        let descriptor = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return Int32(-1) }
            return open(path, O_CREAT | O_RDWR | O_CLOEXEC, mode_t(0o600))
        }
        guard descriptor >= 0 else { return .unavailable }

        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            return .acquired(SingleInstanceLock(descriptor: descriptor))
        }

        let lockError = errno
        close(descriptor)
        return lockError == EWOULDBLOCK ? .heldByAnother : .unavailable
    }
}
