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
    private var boardWindow: BoardWindowController!
    private var config: AppConfig?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let (config, configError) = Self.loadConfig()
        self.config = config
        server = ServerManager(config: config, configError: configError)
        boardWindow = BoardWindowController(server: server)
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
        popover.onFullBoard = { [weak self] in await self?.openFullBoard() ?? false }

        watcher = T3LaunchWatcher(server: server, openBoard: config?.openBoardOnT3Launch ?? true,
                                  showBoard: { [weak self] in await self?.openFullBoard() ?? false })
        watcher.start()

        // The icon reads T3's database itself; the server starts only when a board is opened.
        poller.start()
        // Development aids: "1" = popover content in a window, "board" = the full board window.
        switch ProcessInfo.processInfo.environment["T3K_DEBUG_WINDOW"] {
        case "1": popover.showInWindow()
        case "board": Task { _ = await openFullBoard() }
        default: break
        }
        Self.registerLoginItemOnce()
    }

    /// "Pełna tablica" and T3 Code launches: app window (default) or the default browser.
    private func openFullBoard() async -> Bool {
        switch config?.fullBoardIn ?? .window {
        case .window:
            return await boardWindow.show()
        case .browser:
            await server.ensureRunning()
            guard await server.waitUntilHealthy(timeout: 8) else { return false }
            NSWorkspace.shared.open(ServerManager.boardURL)
            return true
        }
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
