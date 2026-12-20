import Foundation

/// Decides which popover navigations stay inside the web view (the board itself)
/// and which go to the default browser (T3 sessions, anything else).
public enum LinkPolicy {
    public static let port = 3780

    public static func isBoard(_ url: URL) -> Bool {
        if url.absoluteString == "about:blank" { return true }
        guard url.scheme == "http", let host = url.host else { return false }
        return (host == "localhost" || host == "127.0.0.1") && url.port == port
    }
}
