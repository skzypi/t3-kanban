import Foundation
import KanbanCore

/// Asks GitHub once a day which build is current. The only outgoing request is `UpdateRequest`.
@MainActor
final class UpdateChecker {
    var onStatus: (UpdateStatus) -> Void = { _ in }
    private(set) var status: UpdateStatus = .unknown
    var enabled = true {
        didSet {
            guard enabled != oldValue else { return }
            if enabled {
                start()
            } else {
                timer?.invalidate()
                timer = nil
                if status != .updating { setStatus(.unknown) }
            }
        }
    }

    private let localBuild: Int?
    private var timer: Timer?
    private var inFlight = false

    init(localBuild: Int?) {
        self.localBuild = localBuild
    }

    /// First check after `firstDelay`, then every `interval`.
    func start() {
        guard enabled else { return }
        timer?.invalidate()
        let first = Timer(timeInterval: UpdatePolicy.firstDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.checkNow()
                let daily = Timer(timeInterval: UpdatePolicy.interval, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkNow() }
                }
                RunLoop.main.add(daily, forMode: .common)
                self.timer = daily
            }
        }
        RunLoop.main.add(first, forMode: .common)
        timer = first
    }

    /// The app sets this when it launches the updater; a check result must not overwrite it.
    func markUpdating() { setStatus(.updating) }

    /// Lets the app show a verdict (e.g. `.updated`, `.updateFailed`) without a fetch.
    func set(_ newStatus: UpdateStatus) { setStatus(newStatus) }

    func checkNow() {
        guard enabled, !inFlight else { return }
        inFlight = true
        let local = localBuild
        Task {
            let result = await Self.fetch()
            inFlight = false
            guard enabled, status != .updating else { return }
            switch result {
            case .success(let info): setStatus(UpdatePolicy.status(local: local, remote: .success(info)))
            case .failure(let failure):
                switch failure {
                case .parse(let error): setStatus(UpdatePolicy.status(local: local, remote: .failure(error)))
                case .transport(let message): setStatus(.checkFailed(message))
                }
            }
        }
    }

    private enum FetchFailure: Error { case parse(UpdateCheckError), transport(String) }

    private static func fetch() async -> Result<ReleaseInfo, FetchFailure> {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: UpdateRequest.make())
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                return .failure(.transport("HTTP \(http.statusCode)"))
            }
            do { return .success(try ReleaseInfo.parse(plist: data)) } catch {
                return .failure(.parse(error as? UpdateCheckError ?? .badPlist))
            }
        } catch {
            return .failure(.transport(error.localizedDescription))
        }
    }

    private func setStatus(_ new: UpdateStatus) {
        guard new != status else { return }
        status = new
        onStatus(new)
    }
}
