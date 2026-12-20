import Foundation

/// When to start, restart or stop the board server. The app only ever stops
/// a server it started itself (one from `start.command` is left alone).
public enum ServerPlan {
    public enum Action: Equatable, Sendable { case none, start, restartOwned, reloadOnly }

    public static func onHealthCheck(healthy: Bool, ownsRunningProcess: Bool) -> Action {
        // Our own process that does not answer yet is still booting: leave it.
        healthy || ownsRunningProcess ? .none : .start
    }

    public static func onQuit(ownsRunningProcess: Bool) -> Bool { ownsRunningProcess }

    public static func onRestart(healthy: Bool, ownsRunningProcess: Bool) -> Action {
        if ownsRunningProcess { return .restartOwned }
        return healthy ? .reloadOnly : .start
    }
}
