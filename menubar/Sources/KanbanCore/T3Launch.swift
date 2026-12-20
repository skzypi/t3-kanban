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

/// Remembers when the board was last opened. Only a successful opening starts the debounce
/// window; a failed attempt (server did not come up) leaves the next launch free to retry.
public struct T3LaunchGate {
    private var lastOpened: Date?
    private var attemptInFlight = false

    public init() {}

    /// True when this launch should try to open the board. Marks an attempt as running,
    /// so a parallel launch (Beta + Nightly) does not open a second tab.
    public mutating func begin(bundleID: String?, enabled: Bool, now: Date) -> Bool {
        guard !attemptInFlight,
              T3Launch.shouldOpenBoard(bundleID: bundleID, enabled: enabled, lastOpened: lastOpened, now: now)
        else { return false }
        attemptInFlight = true
        return true
    }

    /// Call once per `begin` that returned true. `opened` = the board was really opened.
    public mutating func finish(opened: Bool, now: Date) {
        attemptInFlight = false
        if opened { lastOpened = now }
    }
}
