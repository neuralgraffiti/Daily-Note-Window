import Foundation

enum StartupTrace {
    static func reset() {
        guard let url = LocalCommandDirectory.url(for: "startup.log") else { return }
        try? Data().write(to: url, options: .atomic)
    }

    static func append(_ message: String) {
        guard let url = LocalCommandDirectory.url(for: "startup.log") else { return }
        let line = "\(ISO8601DateFormatter().string(from: Date())) pid=\(ProcessInfo.processInfo.processIdentifier) \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if !FileManager.default.fileExists(atPath: url.path) {
            try? data.write(to: url, options: .atomic)
            return
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            return
        }
    }
}

enum LauncherRuntime {
    static func isPackagedApp(bundleIdentifier: String?, executablePath: String) -> Bool {
        if bundleIdentifier == "com.nar.DailyNoteWindowStandalone" { return true }
        return executablePath.contains(".app/Contents/MacOS/")
    }
}

struct LauncherDiagnostics: Codable {
    let processIdentifier: Int32
    let packagedApp: Bool
    let bundleIdentifier: String?
    let executablePath: String
    let accessibilityTrusted: Bool
    let listenEventTrusted: Bool
    let flagsMonitorInstalled: Bool
    let keyMonitorInstalled: Bool
    let localMonitorInstalled: Bool
    let startedAt: Date
    var lastShortcutAt: Date?

    func write() {
        guard let url = LocalCommandDirectory.url(for: "diagnostics.json") else {
            NSLog("[Daily Note Window] Could not write diagnostics: private directory is unavailable")
            return
        }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(self).write(to: url, options: .atomic)
        } catch {
            NSLog("[Daily Note Window] Could not write diagnostics: %@", error.localizedDescription)
        }
    }
}
