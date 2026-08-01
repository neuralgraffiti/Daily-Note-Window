import AppKit
import Foundation

private extension Notification.Name {
    static let showDailyNoteWindow = Notification.Name("com.nar.daily-note-window.show")
    static let toggleDailyNoteWindow = Notification.Name("com.nar.daily-note-window.toggle")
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
            if arguments.contains("--toggle") {
                DistributedNotificationCenter.default().postNotificationName(
                    .toggleDailyNoteWindow,
                    object: nil,
                    deliverImmediately: true
                )
            } else if arguments.contains("--show") {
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
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(toggleFromNotification(_:)),
            name: .toggleDailyNoteWindow,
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
                self?.toggleDailyNote()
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

        if arguments.contains("--toggle") {
            toggleDailyNote()
        } else if arguments.contains("--show") {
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

    @objc private func toggleFromNotification(_ notification: Notification) {
        toggleDailyNote()
    }

    private func recordShortcutTrigger() {
        diagnostics?.lastShortcutAt = Date()
        diagnostics?.write()
    }

    private func showDailyNote() {
        sendDailyNoteAction(.show)
    }

    private func toggleDailyNote() {
        sendDailyNoteAction(.toggle)
    }

    private func sendDailyNoteAction(_ action: DailyNoteSocketAction) {
        retryTask?.cancel()
        if send(action) { return }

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
                if send(action) { return }
            }
            NSLog("[Daily Note Window V2] Obsidian plugin endpoint did not become ready")
        }
    }

    private func send(_ action: DailyNoteSocketAction) -> Bool {
        switch action {
        case .show:
            return DailyNoteSocketClient.sendShow()
        case .toggle:
            return DailyNoteSocketClient.sendToggle()
        }
    }
}

let application = NSApplication.shared
let delegate = LauncherDelegate()
application.delegate = delegate
StartupTrace.append("top-level entering run loop")
application.run()
StartupTrace.append("run loop returned")
