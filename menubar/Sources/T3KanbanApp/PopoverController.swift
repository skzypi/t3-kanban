import AppKit
import WebKit
import KanbanCore

/// The 420×640 popover: compact board in a web view, native footer, offline panel.
/// Opening it starts the board server on demand (the icon itself needs no server).
@MainActor
final class PopoverController: NSViewController, WKNavigationDelegate, WKUIDelegate, NSPopoverDelegate {
    static let size = NSSize(width: 420, height: 640)

    private let server: ServerManager
    private let popover = NSPopover()
    private let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    private let offlinePanel = NSStackView()
    private let offlineLabel = NSTextField(wrappingLabelWithString: "")
    private lazy var restartButton = FlatButton("Uruchom ponownie", outlined: true, target: self, action: #selector(restart))
    /// T3 data cannot be read (icon "!"), Polish, nil when fine.
    private var iconProblem: String?
    /// The board server did not come up when the popover asked for it.
    private var serverDown = false
    private var isOffline: Bool { iconProblem != nil || serverDown }
    var onRestarted: () -> Void = {}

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
        webView.navigationDelegate = self
        webView.uiDelegate = self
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

        let root = NSStackView(views: [offlinePanel, webView, footer])
        root.orientation = .vertical
        root.spacing = 0
        root.alignment = .width
        webView.setContentHuggingPriority(.defaultLow, for: .vertical)
        offlinePanel.setContentHuggingPriority(.required, for: .vertical)
        root.frame = NSRect(origin: .zero, size: Self.size)
        root.wantsLayer = true
        root.layer?.backgroundColor = Theme.bg.cgColor
        view = root
    }

    /// Footer like the board header: hairline on top, caps buttons, small signature in the middle.
    private func makeFooter() -> NSView {
        let full = FlatButton("Pełna tablica", target: self, action: #selector(openFullBoard))
        let quit = FlatButton("Zakończ", hoverColor: Theme.red, target: self, action: #selector(quit))
        let signature = NSTextField(labelWithAttributedString: Theme.caps("Powered by LORD", size: 9, weight: .medium, color: Theme.line.blended(withFraction: 0.35, of: Theme.muted) ?? Theme.muted, kern: 2))

        let bar = NSView()
        bar.wantsLayer = true
        bar.layer?.backgroundColor = Theme.bg.cgColor
        let hairline = NSView()
        hairline.wantsLayer = true
        hairline.layer?.backgroundColor = Theme.line.cgColor
        for v in [hairline, full, signature, quit] {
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
            quit.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -8),
            quit.centerYAnchor.constraint(equalTo: bar.centerYAnchor, constant: 0.5),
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
        offlinePanel.isHidden = !isOffline
        webView.isHidden = isOffline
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
        webView.stopLoading()
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    private func reloadBoard() {
        webView.load(URLRequest(url: ServerManager.compactURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    @objc private func restart() {
        restartButton.isEnabled = false
        Task {
            await server.restart()
            restartButton.isEnabled = true
            onRestarted()
            openBoard()
        }
    }

    @objc private func openFullBoard() {
        popover.performClose(nil)
        Task {
            await server.ensureRunning()
            if await server.waitUntilHealthy(timeout: 6) { NSWorkspace.shared.open(ServerManager.boardURL) }
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: links → default browser

    /// `window.open(…, '_blank')` from a card click.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        // targetFrame == nil is a new-window request: createWebViewWith handles it.
        guard navigationAction.targetFrame?.isMainFrame == true, let url = navigationAction.request.url,
              !LinkPolicy.isBoard(url) else {
            decisionHandler(.allow)
            return
        }
        NSWorkspace.shared.open(url)
        decisionHandler(.cancel)
    }
}
