import Foundation
import KanbanCore

/// Every 5 s reads T3's database directly (no server needed) and turns it into an icon state.
@MainActor
final class BoardPoller {
    static let interval: TimeInterval = 5

    var onUpdate: (IconState) -> Void = { _ in }
    /// Called at each timer fire (every `interval` seconds), e.g. to keep the server up.
    var onTick: () -> Void = {}
    private(set) var state: IconState = .idle
    /// Why the icon shows "!" (Polish), nil when fine.
    private(set) var problem: String?
    private let repoPath: String?
    private let missingConfig: String
    private let dbPath = LocalBoard.defaultDBPath()
    private let movesURL = ServerManager.dataURL.appendingPathComponent("overrides.json")
    private var timer: Timer?
    private var inFlight = false

    init(repoPath: String?, missingConfig: String) {
        self.repoPath = repoPath
        self.missingConfig = missingConfig
    }

    func start() {
        pollNow()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollNow()
                self?.onTick()
            }
        }
    }

    func pollNow() {
        guard !inFlight else { return }
        inFlight = true
        let repo = repoPath, db = dbPath, moves = movesURL, missing = missingConfig
        Task {
            // SQLite work off the main thread; a busy database may wait up to 2 s.
            let result = await Task.detached(priority: .utility) { () -> Result<BoardCounts, LocalBoardError> in
                guard let repo else { return .failure(LocalBoardError(message: missing)) }
                return LocalBoard.read(repoPath: repo, dbPath: db, movesURL: moves, now: Date())
            }.value
            inFlight = false
            if case .failure(let error) = result { problem = error.message } else { problem = nil }
            state = IconState.from(result.mapError { $0 as Error })
            onUpdate(state)
        }
    }
}
