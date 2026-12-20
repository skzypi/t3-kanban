import Foundation
import KanbanCore

/// Starts the board server (`node server.js`) on demand, for the popover and the browser board.
/// A server the app starts exits by itself after `config.idleExitMinutes` without requests.
/// Stops it on quit only if this app started it.
@MainActor
final class ServerManager {
    nonisolated static let boardURL = URL(string: "http://localhost:3780")!
    nonisolated static let compactURL = URL(string: "http://localhost:3780/?view=compact")!
    /// Health probe target: `HEAD /` is answered by `server.js` with 405 right away (no database, no file read).
    nonisolated static let healthURL = URL(string: "http://localhost:3780/")!
    nonisolated static let dataURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/T3 Kanban/data")
    nonisolated static let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/T3 Kanban/server.log")

    /// Updated when settings change; the idle time applies from the next server start.
    var config: AppConfig?
    private let configError: String?
    private var process: Process?
    /// Server started by an earlier app run (found via the PID file) and adopted as ours.
    private var adoptedPid: Int32?
    /// Last problem worth showing in the popover (Polish), nil when fine.
    private(set) var lastError: String?
    /// Starts made by `keepAlive` since the server last answered (drives the back-off in `ServerPlan`).
    private var failedStarts = 0
    private var lastKeepAliveStart: Date?

    init(config: AppConfig?, configError: String?) {
        self.config = config
        self.configError = configError
        self.lastError = configError
    }

    var ownsRunningProcess: Bool {
        if process?.isRunning == true { return true }
        if let pid = adoptedPid {
            if Self.isAlive(pid) { return true }
            adoptedPid = nil
            removePidFile()
        }
        return false
    }

    private static var pidFileURL: URL { dataURL.appendingPathComponent("server.pid") }
    private func removePidFile() { try? FileManager.default.removeItem(at: Self.pidFileURL) }

    private nonisolated static func isAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    private nonisolated static func commandLine(of pid: Int32) -> String? {
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-p", String(pid), "-o", "command="]
        let pipe = Pipe()
        ps.standardOutput = pipe
        ps.standardError = FileHandle.nullDevice
        guard (try? ps.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// After the app was killed (no Quit) its server keeps running. If the PID file names a live
    /// `node server.js`, adopt it so Quit/Restart handle it. A hand-started server has no PID file.
    private func adoptPreviousServerIfAny() {
        guard process == nil, adoptedPid == nil,
              let contents = try? String(contentsOf: Self.pidFileURL, encoding: .utf8) else { return }
        let pid = ServerPlan.parsePid(contents)
        let alive = pid.map(Self.isAlive) ?? false
        let cmd = alive ? pid.flatMap(Self.commandLine(of:)) : nil
        switch ServerPlan.onPidFile(contents: contents, isAlive: alive, commandLine: cmd) {
        case .adopt(let pid): adoptedPid = pid
        case .discard: removePidFile()
        }
    }

    /// True when something answers on the board port (any HTTP status). Uses a cheap `HEAD /`.
    func isHealthy() async -> Bool {
        var request = URLRequest(url: Self.healthURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
        request.httpMethod = "HEAD"
        let response = try? await URLSession.shared.data(for: request).1
        return ServerHealth.isRunning(statusCode: (response as? HTTPURLResponse)?.statusCode)
    }

    /// Server answers: start/config errors are stale; the keep-alive back-off starts over once it has
    /// stayed up long enough (`ServerPlan.resetsFailedStarts`).
    private func clearStartError() {
        lastError = nil
        if ServerPlan.resetsFailedStarts(healthy: true, lastStart: lastKeepAliveStart) { failedStarts = 0 }
    }

    func ensureRunning() async {
        adoptPreviousServerIfAny()
        let healthy = await isHealthy()
        if healthy { clearStartError() }
        if ServerPlan.onHealthCheck(healthy: healthy, ownsRunningProcess: ownsRunningProcess) == .start {
            start()
        }
    }

    /// Phone access on: called at launch and every poll tick; starts the server when nothing answers.
    /// A healthy server (also one started by hand) is left alone.
    func keepAlive() async {
        guard config?.phoneAccess == true else { return }
        adoptPreviousServerIfAny()
        let healthy = await isHealthy()
        if healthy { clearStartError() }
        if ServerPlan.keepAlive(phoneAccess: config?.phoneAccess == true, healthy: healthy,
                                ownsRunningProcess: ownsRunningProcess,
                                failedStarts: failedStarts, lastStart: lastKeepAliveStart) {
            failedStarts += 1
            lastKeepAliveStart = Date()
            start()
        }
    }

    /// The ⚙ phone switch changed (`config` already holds the new value): restart our own server so
    /// its idle exit matches; start one only when turned on and nothing answers. Never stops a foreign server.
    func applyPhoneAccessChange() async {
        adoptPreviousServerIfAny()
        switch ServerPlan.onPhoneAccessChange(on: config?.phoneAccess == true, ownsRunningProcess: ownsRunningProcess) {
        case .restartOwned:
            stopIfOwned()
            start()
        case .start:
            if !(await isHealthy()) && !ownsRunningProcess { start() }
        default:
            break
        }
    }

    func restart() async {
        adoptPreviousServerIfAny()
        let healthy = await isHealthy()
        switch ServerPlan.onRestart(healthy: healthy, ownsRunningProcess: ownsRunningProcess) {
        case .restartOwned:
            stopIfOwned()
            start()
        case .start:
            start()
        case .reloadOnly, .none:
            break
        }
        _ = await waitUntilHealthy(timeout: 6)
    }

    /// Polls until the server answers or the timeout passes.
    func waitUntilHealthy(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await isHealthy() { clearStartError(); return true }
            try? await Task.sleep(for: .milliseconds(400))
        }
        return false
    }

    func stopIfOwned() {
        guard ServerPlan.onQuit(ownsRunningProcess: ownsRunningProcess) else { return }
        if let process, process.isRunning {
            process.terminationHandler = nil
            process.terminate()
            process.waitUntilExit()
            self.process = nil
        } else if let pid = adoptedPid {
            kill(pid, SIGTERM)
            for _ in 0..<20 where Self.isAlive(pid) { usleep(100_000) }
            if Self.isAlive(pid) { kill(pid, SIGKILL) }
        }
        adoptedPid = nil
        removePidFile()
    }

    private func start() {
        guard let config else { lastError = configError ?? "Brak pliku konfiguracji: \(AppConfig.fileURL.path)"; return }
        if let problem = config.validate() { lastError = problem; return }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: config.nodePath)
        p.arguments = ["--no-warnings", "server.js"]
        p.currentDirectoryURL = URL(fileURLWithPath: config.repoPath)
        try? FileManager.default.createDirectory(at: Self.dataURL, withIntermediateDirectories: true)
        var env = ProcessInfo.processInfo.environment
        env["T3K_DATA_DIR"] = Self.dataURL.path
        env["T3K_IDLE_EXIT_MS"] = String(config.serverIdleExitMs)
        p.environment = env
        if let log = Self.openLog() {
            p.standardOutput = log
            p.standardError = log
        }
        p.terminationHandler = { [weak self] proc in
            let code = proc.terminationStatus
            Task { @MainActor in
                guard let self, self.process === proc else { return }
                self.process = nil
                self.removePidFile()
                self.lastError = ServerPlan.exitMessage(code: code, logPath: Self.logURL.path)
            }
        }
        do {
            try p.run()
            process = p
            try? "\(p.processIdentifier)\n".write(to: Self.pidFileURL, atomically: true, encoding: .utf8)
            lastError = nil
        } catch {
            lastError = "Nie udało się uruchomić serwera: \(error.localizedDescription)"
        }
    }

    private static func openLog() -> FileHandle? {
        let fm = FileManager.default
        try? fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: logURL.path) { fm.createFile(atPath: logURL.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: logURL) else { return nil }
        handle.seekToEndOfFile()
        return handle
    }
}
