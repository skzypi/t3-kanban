import AppKit
import KanbanCore

/// Runs the installer script in the background. The child must outlive this app (install.sh quits it),
/// so its output goes to a plain file, never a pipe.
@MainActor
final class UpdateRunner {
    static let targetBuildKey = "updateTargetBuild"

    var onFinish: (UpdateStatus) -> Void = { _ in }
    private(set) var running = false
    private var runID = 0
    private var finished = false
    private var tooLongReported = false
    private var process: Process?
    private let logURL = UpdateCommand.logURL(home: FileManager.default.homeDirectoryForCurrentUser)

    func run(target: ReleaseInfo, nodePath: String) {
        guard !running else { return }
        let log: FileHandle
        do { log = try openLog() } catch { onFinish(.updateFailed); return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("t3kanban-install-\(UUID().uuidString).sh").path
        let command = UpdateCommand.make(nodePath: nodePath, baseEnv: ProcessInfo.processInfo.environment, tmpFile: tmp)

        let p = Process()
        p.executableURL = URL(fileURLWithPath: command.executable)
        p.arguments = command.arguments
        p.environment = command.environment
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = log
        p.standardError = log

        runID += 1
        let id = runID
        finished = false
        tooLongReported = false
        p.terminationHandler = { [weak self] proc in
            let code = proc.terminationStatus
            Task { @MainActor in self?.terminated(id: id, code: code) }
        }
        do {
            try p.run()
        } catch {
            try? log.write(contentsOf: Data((error.localizedDescription + "\n").utf8))
            try? log.close()
            onFinish(.updateFailed)
            return
        }
        process = p
        try? log.close()
        UserDefaults.standard.set(target.build, forKey: Self.targetBuildKey)
        running = true

        DispatchQueue.main.asyncAfter(deadline: .now() + UpdatePolicy.maxRun) { [weak self] in
            MainActor.assumeIsolated { self?.finish(id: id, .tooLong) }
        }
    }

    func showLog() {
        if FileManager.default.fileExists(atPath: logURL.path) {
            NSWorkspace.shared.open(logURL)
        } else {
            let dir = logURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            NSWorkspace.shared.open(dir)
        }
    }

    private func terminated(id: Int, code: Int32) {
        guard id == runID else { return }
        if code != 0 {
            if tooLongReported {
                // Late failure of a run already reported as too long: report it once.
                tooLongReported = false
                process = nil
                onFinish(.updateFailed)
            } else {
                finish(id: id, .updateFailed)
            }
            return
        }
        // Exit 0 normally means install.sh quit this app. If we are still here, it did not work.
        DispatchQueue.main.asyncAfter(deadline: .now() + UpdatePolicy.exitGrace) { [weak self] in
            MainActor.assumeIsolated { self?.finish(id: id, .updateFailed) }
        }
    }

    /// At most once per run; frees the runner for a new run.
    private func finish(id: Int, _ status: UpdateStatus) {
        guard id == runID, !finished else { return }
        finished = true
        running = false
        if case .tooLong = status { tooLongReported = true } else { process = nil }
        onFinish(status)
    }

    private func openLog() throws -> FileHandle {
        let fm = FileManager.default
        try fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: logURL.path))?[.size] as? Int,
           UpdateCommand.shouldTruncateLog(size: size) {
            try Data().write(to: logURL)
        }
        if !fm.fileExists(atPath: logURL.path) { fm.createFile(atPath: logURL.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: logURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(UpdateCommand.logHeader(date: Date()).utf8))
        return handle
    }
}
