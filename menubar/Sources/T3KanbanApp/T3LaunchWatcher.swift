import AppKit
import KanbanCore

/// When T3 Code (Beta or Nightly) starts: make sure the server runs, then open the board.
@MainActor
final class T3LaunchWatcher {
    private let server: ServerManager
    /// `openBoardOnT3Launch`, updated when settings change.
    var openBoard: Bool
    /// Opens the full board where the settings say (window or browser); true = it opened.
    private let showBoard: () async -> Bool
    private var gate = T3LaunchGate()
    private var token: NSObjectProtocol?

    init(server: ServerManager, openBoard: Bool, showBoard: @escaping () async -> Bool) {
        self.server = server
        self.openBoard = openBoard
        self.showBoard = showBoard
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
            gate.finish(opened: await showBoard(), now: Date())
        }
    }
}
