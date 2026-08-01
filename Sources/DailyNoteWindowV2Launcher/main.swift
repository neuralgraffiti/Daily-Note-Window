import AppKit
import Foundation

private extension Notification.Name {
    static let showDailyNoteWindow = Notification.Name("com.nar.daily-note-window.show")
}

@MainActor
final class LauncherDelegate: NSObject, NSApplicationDelegate {
    private let settings = LauncherSettings()
    private var monitor: GlobalOptionMonitor?
    private var retryTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let arguments = Set(CommandLine.arguments.dropFirst())
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.nar.DailyNoteWindow.development"
        let isPackagedApp = bundleIdentifier == "com.nar.DailyNoteWindowStandalone"
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }

        if existing != nil {
            if arguments.contains("--show") {
                DistributedNotificationCenter.default().postNotificationName(
                    .showDailyNoteWindow,
                    object: nil,
                    deliverImmediately: true
                )
            }
            NSApp.terminate(nil)
            return
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(showFromNotification(_:)),
            name: .showDailyNoteWindow,
            object: nil
        )

        if arguments.contains("--install-login-item") {
            do {
                try settings.enableLaunchAtLogin()
                NSLog(
                    "[Daily Note Window] Launch at login status: %@",
                    settings.launchAtLoginStatusDescription
                )
            } catch {
                NSLog("[Daily Note Window] Could not enable launch at login: %@", error.localizedDescription)
            }
        }

        if isPackagedApp || arguments.contains("--enable-global-shortcut") {
            let monitor = GlobalOptionMonitor { [weak self] in self?.showDailyNote() }
            monitor.start(promptForPermission: true)
            self.monitor = monitor
        }

        if arguments.contains("--show") {
            showDailyNote()
        }

        if !isPackagedApp && !arguments.contains("--enable-global-shortcut") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(12))
                NSApp.terminate(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        retryTask?.cancel()
        monitor?.stop()
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func showFromNotification(_ notification: Notification) {
        showDailyNote()
    }

    private func showDailyNote() {
        retryTask?.cancel()
        if DailyNoteSocketClient.sendShow() { return }

        let obsidianURL = URL(fileURLWithPath: "/Applications/Obsidian.app", isDirectory: true)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: obsidianURL, configuration: configuration) { _, error in
            if let error {
                NSLog("[Daily Note Window V2] Could not start Obsidian: %@", error.localizedDescription)
            }
        }

        retryTask = Task { @MainActor in
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                if DailyNoteSocketClient.sendShow() { return }
            }
            NSLog("[Daily Note Window V2] Obsidian plugin endpoint did not become ready")
        }
    }
}

let application = NSApplication.shared
let delegate = LauncherDelegate()
application.delegate = delegate
application.run()
