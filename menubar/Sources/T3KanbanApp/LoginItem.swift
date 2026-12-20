import AppKit
import ServiceManagement

/// "Uruchamiaj przy logowaniu": the state is always read from the system (the user may change it
/// in System Settings → Login Items), never stored in config.json.
@MainActor
enum LoginItem {
    /// Login items work only for the installed .app bundle, not under `swift run`.
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Turns the login item on or off and returns the real state afterwards.
    static func set(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("T3 Kanban: login item \(on ? "register" : "unregister") failed: \(error)")
        }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        return isEnabled
    }
}
