import Foundation

/// Rule for opening the board when T3 Code starts. Beta and Nightly share one bundle id.
public enum T3Launch {
    public static let bundleID = "com.t3tools.t3code"
    /// Launching Beta and Nightly together should open one tab, not two.
    public static let debounce: TimeInterval = 30

    public static func shouldOpenBoard(bundleID: String?, enabled: Bool, lastOpened: Date?, now: Date) -> Bool {
        guard enabled, bundleID == Self.bundleID else { return false }
        guard let lastOpened else { return true }
        return now.timeIntervalSince(lastOpened) > debounce
    }
}
