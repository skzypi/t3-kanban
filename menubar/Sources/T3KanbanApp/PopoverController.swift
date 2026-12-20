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
    private var settingsScroll: NSScrollView?
    /// Footer centre: `POWERED BY LORD`, replaced by the red update mark while there is one.
    private var signature: NSTextField!
    private let markHost = NSView()
    private var updateMark: String?
    private var gear: SymbolButton!
    private var showingSettings: Bool { settingsView != nil }
    var onRestarted: () -> Void = {}
    /// Builds the settings panel's state and actions (owned by `AppDelegate`).
    var makeSettings: () -> (config: AppConfig?, version: String, change: (AppConfig) -> String?) = {
        (nil, "dev", { _ in nil })
    }
    /// Opens the full board where the settings say; true = it opened.
    var onFullBoard: () async -> Bool = { false }
    /// Update state for the settings panel and its actions (owned by `AppDelegate`).
    var updateInfo: () -> SettingsView.UpdateInfo = { .init(status: .unknown, kind: .developer, release: nil, checking: false) }
    var onStartUpdate: () -> Void = {}
    var onCheckNow: () -> Void = {}
    var onShowUpdateLog: () -> Void = {}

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
    /// While an update is available the centre shows `NOWA WERSJA <short>` in red instead (click → ⚙).
    private func makeFooter() -> NSView {
        let full = FlatButton("Pełna tablica", target: self, action: #selector(openFullBoard))
        let gearButton = SymbolButton(symbol: "gearshape", label: "Ustawienia", target: self, action: #selector(toggleSettings))
        gear = gearButton
        let signature = NSTextField(labelWithAttributedString: Theme.caps("Powered by LORD", size: 9, weight: .medium, color: Theme.line.blended(withFraction: 0.35, of: Theme.muted) ?? Theme.muted, kern: 2))
        self.signature = signature

        let bar = NSView()
        bar.wantsLayer = true
        bar.layer?.backgroundColor = Theme.bg.cgColor
        let hairline = NSView()
        hairline.wantsLayer = true
        hairline.layer?.backgroundColor = Theme.line.cgColor
        for v in [hairline, full, signature, markHost, gearButton] {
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
            centeredMark(markHost, in: bar),
            markHost.centerYAnchor.constraint(equalTo: bar.centerYAnchor, constant: 0.5),
            // Never over its neighbours: the mark truncates instead.
            markHost.leadingAnchor.constraint(greaterThanOrEqualTo: full.trailingAnchor, constant: 8),
            markHost.trailingAnchor.constraint(lessThanOrEqualTo: gearButton.leadingAnchor, constant: -8),
        ])
        refreshMark()
        return bar
    }

    /// Centred when it fits; the neighbour bounds win when it does not.
    private func centeredMark(_ view: NSView, in bar: NSView) -> NSLayoutConstraint {
        let c = view.centerXAnchor.constraint(equalTo: bar.centerXAnchor)
        c.priority = .defaultHigh
        return c
    }

    private func refreshMark() {
        markHost.subviews.forEach { $0.removeFromSuperview() }
        markHost.isHidden = updateMark == nil
        signature?.isHidden = updateMark != nil
        guard let text = updateMark else { return }
        let mark = FlatButton(text, hoverColor: Theme.text, restColor: Theme.red, target: self, action: #selector(openUpdateSettings))
        mark.toolTip = "Aktualizacje w ustawieniach"
        mark.lineBreakMode = .byTruncatingTail
        mark.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        mark.translatesAutoresizingMaskIntoConstraints = false
        markHost.addSubview(mark)
        NSLayoutConstraint.activate([
            mark.topAnchor.constraint(equalTo: markHost.topAnchor),
            mark.bottomAnchor.constraint(equalTo: markHost.bottomAnchor),
            mark.leadingAnchor.constraint(equalTo: markHost.leadingAnchor),
            mark.trailingAnchor.constraint(equalTo: markHost.trailingAnchor),
        ])
    }

    /// A new update status: footer mark (`UpdatePolicy.footerMark`, nil = none) and the open ⚙ panel.
    func updateStatusChanged(mark: String?) {
        updateMark = mark
        guard isViewLoaded else { return }
        refreshMark()
        settingsView?.refreshUpdate()
    }

    @objc private func openUpdateSettings() {
        if !showingSettings { openSettings() }
    }

    /// The popover from the menu bar icon, on ⚙ (a click on the update notification).
    func showSettings(relativeTo button: NSStatusBarButton) {
        if debugWindow == nil && !popover.isShown {
            NSApp.activate()
            toggle(relativeTo: button)
        }
        if !showingSettings { openSettings() }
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
            quit: { [weak self] in self?.quit() },
            updateInfo: { [weak self] in
                self?.updateInfo() ?? .init(status: .unknown, kind: .developer, release: nil, checking: false)
            },
            startUpdate: { [weak self] in self?.onStartUpdate() },
            checkNow: { [weak self] in self?.onCheckNow() },
            showUpdateLog: { [weak self] in self?.showUpdateLog() }))

        // Vertical scrolling only, so every row stays reachable in the 640 px popover. The panel fills
        // the visible height when it is shorter (buttons at the bottom) and grows past it when taller.
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        panel.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(panel)
        scroll.documentView = document
        scroll.translatesAutoresizingMaskIntoConstraints = false
        settingsHost.addSubview(scroll)
        let clip = scroll.contentView
        let fillVisible = panel.heightAnchor.constraint(equalTo: clip.heightAnchor)
        fillVisible.priority = .defaultLow
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: settingsHost.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: settingsHost.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: settingsHost.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: settingsHost.trailingAnchor),
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.widthAnchor.constraint(equalTo: clip.widthAnchor),
            panel.topAnchor.constraint(equalTo: document.topAnchor),
            panel.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            panel.heightAnchor.constraint(greaterThanOrEqualTo: clip.heightAnchor),
            fillVisible,
        ])
        settingsScroll = scroll
        settingsView = panel
        gear.isActive = true
        refreshOffline()
    }

    private func closeSettings() {
        settingsScroll?.removeFromSuperview()
        settingsScroll = nil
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

    /// The updater's log (`update.log`); the popover closes so the log window is in front.
    private func showUpdateLog() {
        popover.performClose(nil)
        onShowUpdateLog()
    }

    @objc private func openFullBoard() {
        popover.performClose(nil)
        Task { _ = await onFullBoard() }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

/// Scroll view document that lays out from the top, so a short settings panel starts at the top.
private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
