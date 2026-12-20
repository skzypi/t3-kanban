import AppKit
import KanbanCore

/// When T3 Code (Beta or Nightly) starts: make sure the server runs, then open the board.
@MainActor
final class T3LaunchWatcher {
    private let server: ServerManager
    private let openBoard: Bool
    private var gate = T3LaunchGate()
    private var token: NSObjectProtocol?

    init(server: ServerManager, openBoard: Bool) {
        self.server = server
        self.openBoard = openBoard
    }

    func start() {
        token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.handleLaunch(bundleID: bundleID) }
        }
    }

    private func handleLaunch(bundleID: String?) {
        guard bundleID == T3Launch.bundleID else { return }
        let open = gate.begin(bundleID: bundleID, enabled: openBoard, now: Date())
        Task {
            await server.ensureRunning()
            guard open else { return }
            let healthy = await server.waitUntilHealthy(timeout: 8)
            if healthy { NSWorkspace.shared.open(ServerManager.boardURL) }
            gate.finish(opened: healthy, now: Date())
        }
    }
}
