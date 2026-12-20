import Foundation
import KanbanCore

/// Asks `/api/board` every 5 s and turns the answer into an icon state.
@MainActor
final class BoardPoller {
    static let interval: TimeInterval = 5
    /// At most one automatic start attempt per this many seconds (no restart loop).
    static let ensureEvery: TimeInterval = 30

    var onUpdate: (IconState) -> Void = { _ in }
    private(set) var state: IconState = .idle
    private let server: ServerManager
    private var timer: Timer?
    private var inFlight = false
    private var lastEnsure: Date?

    init(server: ServerManager) { self.server = server }

    func start() {
        pollNow()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollNow() }
        }
    }

    func pollNow() {
        guard !inFlight else { return }
        inFlight = true
        Task {
            defer { inFlight = false }
            let (result, problem) = await Self.fetchCounts()
            server.noteBoardProblem(problem)
            state = IconState.from(result)
            onUpdate(state)
            if state == .offline, lastEnsure.map({ Date().timeIntervalSince($0) > Self.ensureEvery }) ?? true {
                lastEnsure = Date()
                await server.ensureRunning()
            }
        }
    }

    struct BoardProblem: Error { let message: String }

    /// Result for the icon, plus a user-facing problem when the server answered with an error.
    private nonisolated static func fetchCounts() async -> (Result<BoardCounts, Error>, String?) {
        do {
            let request = URLRequest(url: ServerManager.apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let problem = ServerHealth.problem(statusCode: code, body: data) {
                return (.failure(BoardProblem(message: problem)), problem)
            }
            return (.success(try BoardCounts.parse(data)), nil)
        } catch {
            return (.failure(error), nil)
        }
    }
}
