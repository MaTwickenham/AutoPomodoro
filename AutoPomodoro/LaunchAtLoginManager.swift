import ServiceManagement

enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard #available(macOS 13.0, *) else { return }

        let appService = SMAppService.mainApp
        switch (enabled, appService.status) {
        case (true, .enabled):
            return
        case (false, .notRegistered):
            return
        case (true, _):
            try appService.register()
        case (false, _):
            try appService.unregister()
        }
    }
}
