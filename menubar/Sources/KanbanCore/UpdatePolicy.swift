import Foundation

public enum InstallKind: Equatable, Sendable { case standard, developer }

public enum UpdateStatus: Equatable, Sendable {
    case unknown
    case upToDate
    case available(ReleaseInfo)
    case checkFailed(String)
    case updating
    case updateFailed
    case tooLong
    case updated(String)
}

/// Decisions of the update feature, kept free of AppKit so they can be tested.
public enum UpdatePolicy {
    public static let firstDelay: TimeInterval = 60
    public static let interval: TimeInterval = 86_400
    public static let exitGrace: TimeInterval = 30
    public static let maxRun: TimeInterval = 600
    public static let logLimit = 1_048_576

    /// A missing local build (`swift run`) counts as 0, so any valid remote build is newer.
    public static func status(local: Int?, remote: Result<ReleaseInfo, UpdateCheckError>) -> UpdateStatus {
        switch remote {
        case .success(let info):
            return info.build > (local ?? 0) ? .available(info) : .upToDate
        case .failure(let error):
            switch error {
            case .badPlist: return .checkFailed("zły plik wersji")
            case .badBuild: return .checkFailed("zły numer wersji")
            }
        }
    }

    public static func shouldNotify(remoteBuild: Int, lastNotified: Int?, isDevBuild: Bool) -> Bool {
        if isDevBuild { return false }
        return remoteBuild > (lastNotified ?? 0)
    }

    public static func installKind(repoPath: String, home: String) -> InstallKind {
        let standard = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/T3 Kanban/app")
        let own = URL(fileURLWithPath: repoPath)
        return own.standardizedFileURL.path == standard.standardizedFileURL.path ? .standard : .developer
    }

    public static func launchVerdict(ownBuild: Int?, targetBuild: Int?, ownShort: String) -> UpdateStatus? {
        guard let target = targetBuild else { return nil }
        if let own = ownBuild, own >= target { return .updated(ownShort) }
        return .updateFailed
    }

    public static func stateLine(_ status: UpdateStatus) -> String {
        switch status {
        case .unknown: return ""
        case .upToDate: return "Aktualna wersja"
        case .available(let r): return "Nowa wersja \(r.short) (\(r.build))"
        case .checkFailed(let reason): return "Nie udało się sprawdzić: \(reason)"
        case .updating: return "Aktualizuję… (ok. 1 min)"
        case .updateFailed: return "Aktualizacja nie udała się"
        case .tooLong: return "Aktualizacja trwa za długo"
        case .updated(let short): return "Zaktualizowano do \(short)"
        }
    }

    public static func footerMark(_ status: UpdateStatus) -> String? {
        if case .available(let r) = status { return "NOWA WERSJA \(r.short)" }
        return nil
    }

    public static func notification(for release: ReleaseInfo, kind: InstallKind) -> (title: String, body: String) {
        let body = kind == .standard
            ? "Kliknij ikonę na pasku menu, żeby zaktualizować."
            : "Kliknij ikonę na pasku menu, żeby przypomnieć: przebuduj z repo."
        return ("T3 Kanban \(release.short) jest dostępny", body)
    }
}
