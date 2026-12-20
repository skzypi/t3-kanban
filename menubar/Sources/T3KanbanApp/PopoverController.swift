import AppKit
import WebKit
import KanbanCore

/// The 420×640 popover: compact board in a web view, native footer, offline panel, and the
/// settings panel (gear in the footer) that takes the board's place until "←".
/// Opening it starts the board server on demand (the icon itself needs no server).
@MainActor
final class PopoverController: NSViewController, NSPopoverDelegate {
    static let size = NSSize(width: 420, height: 640)

    private let server: ServerManager
    private let popover = NSPopover()
    private let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    private let links = ExternalLinks()
    private let offlinePanel = NSStackView()
    private let offlineLabel = NSTextField(wrappingLabelWithString: "")
    private lazy var restartButton = FlatButton("Uruchom ponownie", outlined: true, target: self, action: #selector(restart))
    /// T3 data cannot be read (icon "!"), Polish, nil when fine.
    private var iconProblem: String?
    /// The board server did not come up when the popover asked for it.
    private var serverDown = false
    private var isOffline: Bool { iconProblem != nil || serverDown }
    private let settingsHost = NSView()
    private var settingsView: SettingsView?
    private var gear: SymbolButton!
    private var showingSettings: Bool { settingsView != nil }
    var onRestarted: () -> Void = {}
    /// Builds the settings panel's state and actions (owned by `AppDelegate`).
    var makeSettings: () -> (config: AppConfig?, version: String, change: (AppConfig) -> String?) = {
        (nil, "dev", { _ in nil })
    }
    /// Opens the full board where the settings say; true = it opened.
    var onFullBoard: () async -> Bool = { false }

    init(server: ServerManager) {
        self.server = server
        super.init(nibName: nil, bundle: nil)
        popover.behavior = .transient
        popover.contentSize = Self.size
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentViewController = self
        popover.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func loadView() {
        webView.navigationDelegate = links
        webView.uiDelegate = links
        webView.underPageBackgroundColor = Theme.bg

        offlineLabel.alignment = .center
        offlineLabel.textColor = Theme.muted
        offlineLabel.font = Theme.font(13, .regular)
        offlinePanel.orientation = .vertical
        offlinePanel.spacing = 16
        offlinePanel.edgeInsets = NSEdgeInsets(top: 28, left: 24, bottom: 28, right: 24)
        offlinePanel.addArrangedSubview(offlineLabel)
        offlinePanel.addArrangedSubview(restartButton)
        offlinePanel.isHidden = true

        let footer = makeFooter()

        settingsHost.isHidden = true
        settingsHost.setContentHuggingPriority(.defaultLow, for: .vertical)

        let root = NSStackView(views: [offlinePanel, webView, settingsHost, footer])
        root.orientation = .vertical
        root.spacing = 0
        root.alignment = .width
        webView.setContentHuggingPriority(.defaultLow, for: .vertical)
        offlinePanel.setContentHuggingPriority(.required, for: .vertical)
        root.frame = NSRect(origin: .zero, size: Self.size)
        settingsHost.widthAnchor.constraint(equalTo: root.widthAnchor).isActive = true
        root.wantsLayer = true
        root.layer?.backgroundColor = Theme.bg.cgColor
        view = root
    }

    /// Footer like the board header: hairline on top, `PEŁNA TABLICA · POWERED BY LORD · ⚙`.
    private func makeFooter() -> NSView {
        let full = FlatButton("Pełna tablica", target: self, action: #selector(openFullBoard))
        let gearButton = SymbolButton(symbol: "gearshape", label: "Ustawienia", target: self, action: #selector(toggleSettings))
        gear = gearButton
        let signature = NSTextField(labelWithAttributedString: Theme.caps("Powered by LORD", size: 9, weight: .medium, color: Theme.line.blended(withFraction: 0.35, of: Theme.muted) ?? Theme.muted, kern: 2))

        let bar = NSView()
        bar.wantsLayer = true
        bar.layer?.backgroundColor = Theme.bg.cgColor
        let hairline = NSView()
        hairline.wantsLayer = true
        hairline.layer?.backgroundColor = Theme.line.cgColor
        for v in [hairline, full, signature, gearButton] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
        }
        NSLayoutConstraint.activate([
            bar.heightAnchor.constraint(equalToConstant: 38),
            hairline.topAnchor.constraint(equalTo: bar.topAnchor),
            hairline.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),
            full.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
            full.centerYAnchor.constraint(equalTo: bar.centerYAnchor, constant: 0.5),
            gearButton.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -6),
            gearButton.centerYAnchor.constraint(equalTo: bar.centerYAnchor, constant: 0.5),
            signature.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            signature.centerYAnchor.constraint(equalTo: bar.centerYAnchor, constant: 0.5),
        ])
        return bar
    }

    /// Paint the popover frame (and its arrow) in the board background.
    override func viewDidAppear() {
        super.viewDidAppear()
        if let frame = view.window?.contentView?.superview {
            frame.wantsLayer = true
            frame.layer?.backgroundColor = Theme.bg.cgColor
        }
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if popover.isShown { popover.performClose(nil); return }
        _ = view
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        refreshOffline()
        openBoard()
    }

    /// Development aid (`T3K_DEBUG_WINDOW=1`): the same content in a normal window,
    /// for when a menu bar manager hides the status item.
    func showInWindow() {
        popover.contentViewController = nil
        let window = NSWindow(contentViewController: self)
        window.title = "T3 Kanban (debug)"
        window.setContentSize(Self.size)
        window.appearance = NSAppearance(named: .darkAqua)
        window.center()
        window.makeKeyAndOrderFront(nil)
        debugWindow = window
        refreshOffline()
        openBoard()
    }
    private var debugWindow: NSWindow?

    private var isVisible: Bool { popover.isShown || debugWindow != nil }

    /// Called on every poll result (`problem` explains an `.offline` icon).
    func show(state: IconState, problem: String?) {
        let wasOffline = isOffline
        iconProblem = state == .offline ? (problem ?? "Nie mogę odczytać danych T3.") : nil
        guard isViewLoaded else { return }
        refreshOffline()
        if wasOffline && !isOffline && isVisible { reloadBoard() }
    }

    private func refreshOffline() {
        offlinePanel.isHidden = !isOffline || showingSettings
        webView.isHidden = isOffline || showingSettings
        settingsHost.isHidden = !showingSettings
        offlineLabel.stringValue = (iconProblem ?? server.lastError ?? "Serwer tablicy nie odpowiada.")
            + "\n\nLog: \(ServerManager.logURL.path)"
    }

    /// Start the server if needed (first open after idle takes ~1 s), then load the compact board.
    private func openBoard() {
        Task {
            await server.ensureRunning()
            let healthy = await server.waitUntilHealthy(timeout: 6)
            serverDown = !healthy
            refreshOffline()
            if healthy && isVisible { reloadBoard() }
        }
    }

    /// Closed popover: unload the board so its page stops polling the server
    /// every 5 s; `toggle` loads it again on the next open.
    func popoverDidClose(_ notification: Notification) {
        closeSettings()
        webView.stopLoading()
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    private func reloadBoard() {
        webView.load(URLRequest(url: ServerManager.compactURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    @objc private func restart() {
        restartButton.isEnabled = false
        settingsView?.setRestarting(true)
        Task {
            await server.restart()
            restartButton.isEnabled = true
            closeSettings()
            onRestarted()
            openBoard()
        }
    }

    // MARK: settings

    @objc private func toggleSettings() {
        if showingSettings { closeSettings() } else { openSettings() }
    }

    /// Built fresh on every open, so it shows the current config and login item state.
    private func openSettings() {
        let state = makeSettings()
        let panel = SettingsView(config: state.config, version: state.version, actions: .init(
            back: { [weak self] in self?.closeSettings() },
            change: state.change,
            restart: { [weak self] in self?.restart() },
            showLog: { [weak self] in self?.showLog() },
            quit: { [weak self] in self?.quit() }))
        panel.translatesAutoresizingMaskIntoConstraints = false
        settingsHost.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: settingsHost.topAnchor),
            panel.bottomAnchor.constraint(equalTo: settingsHost.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: settingsHost.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: settingsHost.trailingAnchor),
        ])
        settingsView = panel
        gear.isActive = true
        refreshOffline()
    }

    private func closeSettings() {
        settingsView?.removeFromSuperview()
        settingsView = nil
        gear?.isActive = false
        if isViewLoaded { refreshOffline() }
    }

    /// The server log in the default app (Console); its folder when there is no log yet.
    private func showLog() {
        popover.performClose(nil)
        let log = ServerManager.logURL
        if FileManager.default.fileExists(atPath: log.path) {
            NSWorkspace.shared.open(log)
        } else {
            let dir = log.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            NSWorkspace.shared.open(dir)
        }
    }

    @objc private func openFullBoard() {
        popover.performClose(nil)
        Task { _ = await onFullBoard() }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
