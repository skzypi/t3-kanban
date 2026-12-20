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

    // MARK: Phone access (keep the server up)

    /// After this many failed starts in a row, `keepAlive` slows down to one start per `slowStartInterval`.
    public static let fastStartAttempts = 3
    public static let slowStartInterval: TimeInterval = 60
    /// A server counts as a healthy start (back-off starts over) once it answers this long after the last
    /// keep-alive start; one that answers once and crashes seconds later keeps counting as failed.
    public static let healthyResetAfter: TimeInterval = 30

    /// True = set the failed-start count back to 0.
    public static func resetsFailedStarts(healthy: Bool, lastStart: Date?, now: Date = Date()) -> Bool {
        guard healthy else { return false }
        guard let lastStart else { return true }
        return now.timeIntervalSince(lastStart) >= healthyResetAfter
    }

    /// Periodic check while phone access is on: true = start the server now. Starts only when
    /// nothing answers and we do not own a booting process (same rule as `onHealthCheck`).
    /// Back-off: from `fastStartAttempts` failed starts in a row, at most one start per `slowStartInterval`
    /// (`lastStart` = time of the last keep-alive start); see `resetsFailedStarts`.
    public static func keepAlive(phoneAccess: Bool, healthy: Bool, ownsRunningProcess: Bool,
                                 failedStarts: Int = 0, lastStart: Date? = nil, now: Date = Date()) -> Bool {
        guard phoneAccess, onHealthCheck(healthy: healthy, ownsRunningProcess: ownsRunningProcess) == .start else { return false }
        guard failedStarts >= fastStartAttempts, let lastStart else { return true }
        return now.timeIntervalSince(lastStart) >= slowStartInterval
    }

    /// The ⚙ switch changed: restart our own server so its idle-exit setting matches the new value;
    /// with no own server, start one only when turned on. A foreign server is never touched.
    public static func onPhoneAccessChange(on: Bool, ownsRunningProcess: Bool) -> Action {
        if ownsRunningProcess { return .restartOwned }
        return on ? .start : .none
    }

    // MARK: On demand

    /// The app starts the server only for the board (popover, browser) and lets it exit after this
    /// many milliseconds without requests (`T3K_IDLE_EXIT_MS` in `server.js`).
    public static let idleExitMs = 600_000

    /// What to show after our server exited: nil for code 0 (the normal idle exit).
    public static func exitMessage(code: Int32, logPath: String) -> String? {
        code == 0 ? nil : "Serwer tablicy zakończył się (kod \(code)). Log: \(logPath)"
    }

    public static func onRestart(healthy: Bool, ownsRunningProcess: Bool) -> Action {
        if ownsRunningProcess { return .restartOwned }
        return healthy ? .reloadOnly : .start
    }

    // MARK: PID file (adopt a server that an earlier app run started)

    public enum PidFileDecision: Equatable, Sendable {
        /// The process is our own leftover server: treat it as owned.
        case adopt(Int32)
        /// Missing, garbage, dead or foreign process: ignore it and delete the file.
        case discard
    }

    /// First line of the PID file as a positive pid, else nil.
    public static func parsePid(_ contents: String?) -> Int32? {
        guard let line = contents?.split(whereSeparator: \.isNewline).first,
              let pid = Int32(line.trimmingCharacters(in: .whitespaces)), pid > 1 else { return nil }
        return pid
    }

    /// True for `.../node [flags] server.js` (the way the app launches the board server).
    /// Guards against pid reuse: an unrelated process with the same pid does not match.
    public static func isOurServerCommand(_ commandLine: String?) -> Bool {
        guard let parts = commandLine?.split(separator: " ", omittingEmptySubsequences: true),
              let exe = parts.first, parts.count >= 2 else { return false }
        let name = exe.split(separator: "/").last.map(String.init) ?? ""
        guard name == "node" || name.hasPrefix("node") else { return false }
        return parts.dropFirst().contains { $0 == "server.js" || $0.hasSuffix("/server.js") }
    }

    public static func onPidFile(contents: String?, isAlive: Bool, commandLine: String?) -> PidFileDecision {
        guard let pid = parsePid(contents), isAlive, isOurServerCommand(commandLine) else { return .discard }
        return .adopt(pid)
    }
}
