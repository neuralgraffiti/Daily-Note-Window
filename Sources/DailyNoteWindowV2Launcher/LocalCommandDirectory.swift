import Darwin
import Foundation

enum LocalCommandDirectory {
    static let path = "/tmp/com.nar.daily-note-window-\(getuid())"
    static let socketPath = "\(path)/command.sock"

    static func url(for filename: String) -> URL? {
        guard isPrivateDirectoryAvailable() else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent(filename)
    }

    private static func isPrivateDirectoryAvailable() -> Bool {
        let created = path.withCString { mkdir($0, 0o700) == 0 }
        guard created || errno == EEXIST else { return false }

        var attributes = stat()
        guard path.withCString({ lstat($0, &attributes) == 0 }) else { return false }
        return attributes.st_uid == getuid()
            && (attributes.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
            && (attributes.st_mode & 0o7777) == 0o700
    }
}
