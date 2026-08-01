import Darwin
import Foundation

enum DailyNoteSocketAction: String {
    case show
    case toggle
}

enum DailyNoteSocketClient {
    static let socketPath = "/tmp/com.nar.daily-note-window-v2.sock"

    static func sendShow() -> Bool {
        send(.show)
    }

    static func sendToggle() -> Bool {
        send(.toggle)
    }

    static func message(for action: DailyNoteSocketAction) -> String {
        "{\"action\":\"\(action.rawValue)\"}\n"
    }

    private static func send(_ action: DailyNoteSocketAction) -> Bool {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return false }

        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            destination.initializeMemory(as: UInt8.self, repeating: 0)
            for (index, byte) in pathBytes.enumerated() {
                destination[index] = UInt8(bitPattern: byte)
            }
        }

        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                connect(descriptor, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return false }

        let payload = Array(message(for: action).utf8)
        return payload.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return false }
            return Darwin.write(descriptor, base, bytes.count) == bytes.count
        }
    }
}
