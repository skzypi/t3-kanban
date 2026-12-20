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
    private var configURL = AppConfig.fileURL
    private var checker: UpdateChecker!
    private var notifier: UpdateNotifier!
    private var runner: UpdateRunner!
    /// The last release a check offered; kept so "Aktualizuj" can be retried after a failure.
    private var lastRelease: ReleaseInfo?
    private var localBuild: Int?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainMenu.install()
        let (config, configError) = loadConfig()
        self.config = config
        server = ServerManager(config: config, configError: configError)
        boardWindow = BoardWindowController(server: server)
        popover = PopoverController(server: server)
        status = StatusItemController()
        status.style = config?.iconStyle ?? .both
        poller = BoardPoller(repoPath: config?.repoPath,
                             missingConfig: configError ?? "Brak pliku konfiguracji: \(AppConfig.fileURL.path)")

        status.onClick = { [weak self] button in self?.popover.toggle(relativeTo: button) }
        poller.onUpdate = { [weak self] state in
            self?.status.update(state)
            self?.popover.show(state: state, problem: self?.poller.problem)
        }
        popover.onRestarted = { [weak self] in self?.poller.pollNow() }
        popover.onFullBoard = { [weak self] in await self?.openFullBoard() ?? false }
        popover.makeSettings = { [weak self] in
            let info = Bundle.main.infoDictionary
            let version = AppConfig.versionLabel(short: info?["CFBundleShortVersionString"] as? String,
                                                 build: info?["CFBundleVersion"] as? String)
            return (self?.config, version, { [weak self] next in self?.apply(next) })
        }

        setUpUpdates()

        watcher = T3LaunchWatcher(server: server, openBoard: config?.openBoardOnT3Launch ?? true,
                                  showBoard: { [weak self] in await self?.openFullBoard() ?? false })
        watcher.start()

        // The icon reads T3's database itself; the server starts only when a board is opened,
        // or always when phone access is on (keep-alive at launch and on every tick).
        poller.onTick = { [weak self] in
            guard let server = self?.server else { return }
            Task { await server.keepAlive() }
        }
        poller.start()
        Task { await server.keepAlive() }
        // Development aids: "1" = popover content in a window, "board" = the full board window.
        switch ProcessInfo.processInfo.environment["T3K_DEBUG_WINDOW"] {
        case "1": popover.showInWindow()
        case "board": Task { _ = await openFullBoard() }
        default: break
        }
        Self.registerLoginItemOnce()
    }

    /// A change from the settings panel: save it, then hand it to the parts that use it.
    /// The idle time reaches the server at its next start; the phone switch applies at once. Returns a Polish error if saving failed.
    private func apply(_ next: AppConfig) -> String? {
        let phoneChanged = next.phoneAccess != config?.phoneAccess
        config = next
        server.config = next
        if phoneChanged { Task { await server.applyPhoneAccessChange() } }
        watcher.openBoard = next.openBoardOnT3Launch
        status.style = next.iconStyle
        checker.enabled = next.checkForUpdates   // turning it on schedules the first check again
        do {
            try next.save(to: configURL)
            return nil
        } catch {
            NSLog("T3 Kanban: saving \(configURL.path) failed: \(error)")
            return "Nie udało się zapisać ustawień: \(error.localizedDescription)"
        }
    }

    // MARK: updates

    /// Checker, notifier and runner; shows the verdict of an update the previous app started.
    private func setUpUpdates() {
        let info = Bundle.main.infoDictionary
        localBuild = Int(info?["CFBundleVersion"] as? String ?? "")
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        checker = UpdateChecker(localBuild: localBuild)
        notifier = UpdateNotifier()
        runner = UpdateRunner()

        checker.onStatus = { [weak self] status in self?.updateStatusChanged(status) }
        notifier.onClick = { [weak self] in
            guard let self, let button = self.status.button else { return }
            self.popover.showSettings(relativeTo: button)
        }
        runner.onFinish = { [weak self] status in
            // A failed run must not be reported again at the next launch of this same build;
            // after "trwa za długo" the installer may still finish, so the target stays.
            if status == .updateFailed { UserDefaults.standard.removeObject(forKey: UpdateRunner.targetBuildKey) }
            self?.checker.set(status)
        }
        popover.updateInfo = { [weak self] in
            guard let self else { return .init(status: .unknown, kind: .developer, release: nil, checking: false) }
            return .init(status: self.checker.status, kind: self.installKind, release: self.lastRelease,
                         checking: self.config?.checkForUpdates ?? true)
        }
        popover.onStartUpdate = { [weak self] in self?.startUpdate() }
        popover.onCheckNow = { [weak self] in self?.checker.checkNow() }
        popover.onShowUpdateLog = { [weak self] in self?.runner.showLog() }

        // Switch first: turning the checker off resets its status, which would hide the verdict.
        checker.enabled = config?.checkForUpdates ?? true
        let defaults = UserDefaults.standard
        let target = defaults.object(forKey: UpdateRunner.targetBuildKey) as? Int
        if let verdict = UpdatePolicy.launchVerdict(ownBuild: localBuild, targetBuild: target, ownShort: short) {
            checker.set(verdict)
            defaults.removeObject(forKey: UpdateRunner.targetBuildKey)
        }
        checker.start()
    }

    /// No config means no known install: treat it as a developer install (no "Aktualizuj").
    private var installKind: InstallKind {
        guard let config else { return .developer }
        return UpdatePolicy.installKind(repoPath: config.repoPath,
                                        home: FileManager.default.homeDirectoryForCurrentUser.path)
    }

    private func updateStatusChanged(_ status: UpdateStatus) {
        switch status {
        case .available(let release):
            lastRelease = release
            notifier.notifyIfNeeded(release, kind: installKind, isDevBuild: localBuild == nil)
        case .upToDate, .updated:
            lastRelease = nil
        default:
            break
        }
        popover.updateStatusChanged(mark: UpdatePolicy.footerMark(status))
    }

    private func startUpdate() {
        guard let config, let release = lastRelease, installKind == .standard, !runner.running else { return }
        checker.markUpdating()
        runner.run(target: release, nodePath: config.nodePath)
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

    /// Click on the Dock icon (shown while the board window is open): bring the board window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { _ = await boardWindow.show() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        server.stopIfOwned()
    }

    /// `T3K_CONFIG` overrides the config path (for `swift run` during development).
    private func loadConfig() -> (AppConfig?, String?) {
        let url = ProcessInfo.processInfo.environment["T3K_CONFIG"].map(URL.init(fileURLWithPath:)) ?? AppConfig.fileURL
        configURL = url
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
