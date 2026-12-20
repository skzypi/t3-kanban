import Foundation
import KanbanCore

/// Keeps the board server (`node server.js`) alive. Stops it only if this app started it.
@MainActor
final class ServerManager {
    nonisolated static let boardURL = URL(string: "http://localhost:3780")!
    nonisolated static let compactURL = URL(string: "http://localhost:3780/?view=compact")!
    nonisolated static let apiURL = URL(string: "http://localhost:3780/api/board")!
    nonisolated static let dataURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/T3 Kanban/data")
    nonisolated static let logURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/T3 Kanban/server.log")

    private let config: AppConfig?
    private let configError: String?
    private var process: Process?
    /// Last problem worth showing in the popover (Polish), nil when fine.
    private(set) var lastError: String?

    init(config: AppConfig?, configError: String?) {
        self.config = config
        self.configError = configError
        self.lastError = configError
    }

    var ownsRunningProcess: Bool { process?.isRunning == true }

    /// True when something answers on the board port (any HTTP status).
    func isHealthy() async -> Bool {
        let request = URLRequest(url: Self.apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
        let response = try? await URLSession.shared.data(for: request).1
        return ServerHealth.isRunning(statusCode: (response as? HTTPURLResponse)?.statusCode)
    }

    private static let boardProblemPrefix = "Tablica zwraca błąd"

    /// Server answers: start/config errors are stale, a board error stays until the poller clears it.
    private func clearStartError() {
        if lastError?.hasPrefix(Self.boardProblemPrefix) != true { lastError = nil }
    }

    /// The poller reports what `/api/board` said (nil = fine).
    func noteBoardProblem(_ problem: String?) {
        if let problem { lastError = problem } else if lastError?.hasPrefix(Self.boardProblemPrefix) == true { lastError = nil }
    }

    func ensureRunning() async {
        let healthy = await isHealthy()
        if healthy { clearStartError() }
        if ServerPlan.onHealthCheck(healthy: healthy, ownsRunningProcess: ownsRunningProcess) == .start {
            start()
        }
    }

    func restart() async {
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
        guard ServerPlan.onQuit(ownsRunningProcess: ownsRunningProcess), let process else { return }
        process.terminationHandler = nil
        process.terminate()
        process.waitUntilExit()
        self.process = nil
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
                self.lastError = "Serwer tablicy zakończył się (kod \(code)). Log: \(Self.logURL.path)"
            }
        }
        do {
            try p.run()
            process = p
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
