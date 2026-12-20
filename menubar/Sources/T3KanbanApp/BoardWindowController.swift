import AppKit
import WebKit
import KanbanCore

/// "Pełna tablica" in an app window: the browser board (`http://localhost:3780`) in a web view.
/// The window and its page exist only while it is open, so a closed window costs no memory and
/// does not keep the on-demand server awake. Size and position are remembered by AppKit.
/// The app shows a Dock icon only while this window is open.
@MainActor
final class BoardWindowController: NSObject, NSWindowDelegate {
    static let defaultSize = NSSize(width: 1200, height: 800)
    static let autosaveName = "T3KanbanBoard"

    private let server: ServerManager
    private let links = ExternalLinks()
    private var window: NSWindow?
    private var webView: WKWebView?
    /// The board page (not the problem text) is loaded: showing the window again keeps it as it is.
    private var showingBoard = false

    init(server: ServerManager) {
        self.server = server
    }

    /// Bring the window up at once; the page loads as soon as the server answers.
    /// Returns false when the server did not come up (the window then explains why).
    @discardableResult
    func show() async -> Bool {
        let window = self.window ?? makeWindow()
        // While the window is open the app is a regular one: Dock icon, Cmd-Tab, and it may come
        // to the front even when opened without a click in this app (e.g. on T3 Code's launch).
        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        await server.ensureRunning()
        guard await server.waitUntilHealthy(timeout: 8) else {
            showProblem(server.lastError ?? "Serwer tablicy nie odpowiada.")
            return false
        }
        if !showingBoard { reload() }
        return true
    }

    func reload() {
        showingBoard = webView != nil
        webView?.load(URLRequest(url: ServerManager.boardURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    private func makeWindow() -> NSWindow {
        let config = WKWebViewConfiguration()
        let web = WKWebView(frame: NSRect(origin: .zero, size: Self.defaultSize), configuration: config)
        web.navigationDelegate = links
        web.uiDelegate = links
        web.underPageBackgroundColor = Theme.bg

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "T3 Kanban"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Theme.bg
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 640, height: 420)
        window.contentView = web
        window.delegate = self
        window.center()
        // Restores the last size and position if there is one (else keeps the centred default).
        window.setFrameAutosaveName(Self.autosaveName)
        self.window = window
        self.webView = web
        return window
    }

    private func showProblem(_ text: String) {
        let escaped = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        let html = """
        <body style="background:#0d0d0f;color:#8b8b96;font:14px -apple-system;display:grid;place-items:center;height:90vh;text-align:center">
        <div>\(escaped)<br><br>Log: \(ServerManager.logURL.path)</div></body>
        """
        showingBoard = false
        webView?.loadHTMLString(html, baseURL: nil)
    }

    /// Coming back to the window after the server went to sleep: start it again; the page
    /// ("Tablica śpi…") recovers by itself once it answers.
    func windowDidBecomeKey(_ notification: Notification) {
        Task { await server.ensureRunning() }
    }

    func windowWillClose(_ notification: Notification) {
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        window?.delegate = nil
        window?.contentView = nil
        webView = nil
        window = nil
        showingBoard = false
        // Back to menu bar only: no Dock icon without the window.
        NSApp.setActivationPolicy(.accessory)
    }
}
