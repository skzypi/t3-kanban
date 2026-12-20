import AppKit
import WebKit
import KanbanCore

/// Web view delegate shared by the popover and the board window: the board itself stays in the
/// web view, everything else (T3 sessions, other links) opens in the default browser (`LinkPolicy`).
@MainActor
final class ExternalLinks: NSObject, WKNavigationDelegate, WKUIDelegate {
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
