import AppKit
import ServiceManagement
import KanbanCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var server: ServerManager!
    private var poller: BoardPoller!
    private var status: StatusItemController!
    private var popover: PopoverController!
    private var watcher: T3LaunchWatcher!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let (config, configError) = Self.loadConfig()
        server = ServerManager(config: config, configError: configError)
        popover = PopoverController(server: server)
        status = StatusItemController()
        poller = BoardPoller(repoPath: config?.repoPath,
                             missingConfig: configError ?? "Brak pliku konfiguracji: \(AppConfig.fileURL.path)")

        status.onClick = { [weak self] button in self?.popover.toggle(relativeTo: button) }
        poller.onUpdate = { [weak self] state in
            self?.status.update(state)
            self?.popover.show(state: state, problem: self?.poller.problem)
        }
        popover.onRestarted = { [weak self] in self?.poller.pollNow() }

        watcher = T3LaunchWatcher(server: server, openBoard: config?.openBoardOnT3Launch ?? true)
        watcher.start()

        // The icon reads T3's database itself; the server starts only when a board is opened.
        poller.start()
        if ProcessInfo.processInfo.environment["T3K_DEBUG_WINDOW"] == "1" { popover.showInWindow() }
        Self.registerLoginItemOnce()
    }

    func applicationWillTerminate(_ notification: Notification) {
        server.stopIfOwned()
    }

    /// `T3K_CONFIG` overrides the config path (for `swift run` during development).
    private static func loadConfig() -> (AppConfig?, String?) {
        let url = ProcessInfo.processInfo.environment["T3K_CONFIG"].map(URL.init(fileURLWithPath:)) ?? AppConfig.fileURL
        do {
            return (try AppConfig.load(from: url), nil)
        } catch {
            return (nil, "Brak lub błąd pliku konfiguracji: \(url.path). Uruchom menubar/install.sh.")
        }
    }

    /// Register once; afterwards the user's choice in System Settings → Login Items wins.
    private static func registerLoginItemOnce() {
        let key = "loginItemRegistered"
        guard !UserDefaults.standard.bool(forKey: key), Bundle.main.bundleURL.pathExtension == "app" else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            NSLog("T3 Kanban: login item registration failed: \(error)")
        }
    }
}
