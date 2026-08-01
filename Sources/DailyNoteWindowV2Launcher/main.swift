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
    private var diagnostics: LauncherDiagnostics?

    func applicationDidFinishLaunching(_ notification: Notification) {
        StartupTrace.append("applicationDidFinishLaunching entered")
        NSApp.setActivationPolicy(.accessory)
        let arguments = Set(CommandLine.arguments.dropFirst())
        let executablePath = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path
        let isPackagedApp = LauncherRuntime.isPackagedApp(
            bundleIdentifier: Bundle.main.bundleIdentifier,
            executablePath: executablePath
        )
        let bundleIdentifier = Bundle.main.bundleIdentifier
            ?? (isPackagedApp
                ? "com.nar.DailyNoteWindowStandalone"
                : "com.nar.DailyNoteWindow.development")
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        let existingDescription = existing?.processIdentifier.description ?? "none"
        StartupTrace.append(
            "identity bundle=\(bundleIdentifier) packaged=\(isPackagedApp) path=\(executablePath) existing=\(existingDescription)"
        )

        if existing != nil {
            StartupTrace.append("terminating as duplicate")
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

        if isPackagedApp {
            ProcessInfo.processInfo.disableAutomaticTermination("Global Daily Note shortcut listener")
            ProcessInfo.processInfo.disableSuddenTermination()
        }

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
            let monitor = GlobalOptionMonitor { [weak self] in
                self?.recordShortcutTrigger()
                self?.showDailyNote()
            }
            let status = monitor.start(promptForPermission: true)
            self.monitor = monitor
            diagnostics = LauncherDiagnostics(
                processIdentifier: ProcessInfo.processInfo.processIdentifier,
                packagedApp: isPackagedApp,
                bundleIdentifier: Bundle.main.bundleIdentifier,
                executablePath: executablePath,
                accessibilityTrusted: status.accessibilityTrusted,
                listenEventTrusted: status.listenEventTrusted,
                flagsMonitorInstalled: status.flagsMonitorInstalled,
                keyMonitorInstalled: status.keyMonitorInstalled,
                localMonitorInstalled: status.localMonitorInstalled,
                startedAt: Date(),
                lastShortcutAt: nil
            )
            diagnostics?.write()
            StartupTrace.append(
                "monitors ax=\(status.accessibilityTrusted) listen=\(status.listenEventTrusted) flags=\(status.flagsMonitorInstalled) keys=\(status.keyMonitorInstalled)"
            )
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

    private func recordShortcutTrigger() {
        diagnostics?.lastShortcutAt = Date()
        diagnostics?.write()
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
StartupTrace.append("top-level entering run loop")
application.run()
StartupTrace.append("run loop returned")
