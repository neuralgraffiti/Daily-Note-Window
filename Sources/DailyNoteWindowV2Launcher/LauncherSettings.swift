import ServiceManagement

@MainActor
final class LauncherSettings {
    var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    var launchAtLoginStatusDescription: String {
        String(describing: SMAppService.mainApp.status)
    }

    func enableLaunchAtLogin() throws {
        guard !launchAtLoginEnabled else { return }
        try SMAppService.mainApp.register()
    }
}
