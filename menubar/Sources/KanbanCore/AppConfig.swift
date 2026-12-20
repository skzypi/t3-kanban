import Foundation

/// Where "Pełna tablica" (and a T3 Code launch) opens the full board.
public enum BoardTarget: String, Codable, CaseIterable, Sendable { case window, browser }

/// What the menu bar icon shows next to the glyph.
public enum IconStyle: String, Codable, CaseIterable, Sendable { case both, answerOnly, dot }

/// `config.json`: paths written by `install.sh` (apps started by LaunchServices get no shell PATH)
/// plus the settings from the popover's settings panel. Every setting is optional in the file,
/// and a missing or unknown value falls back to its default, so older files keep working.
public struct AppConfig: Codable, Equatable, Sendable {
    public var repoPath: String
    public var nodePath: String
    /// Open the board when T3 Code starts.
    public var openBoardOnT3Launch: Bool
    public var fullBoardIn: BoardTarget
    public var iconStyle: IconStyle
    /// Idle minutes before a server the app started exits; one of `idleExitMinuteChoices`.
    public var idleExitMinutes: Int
    /// Keep the board server always up, so the board can be opened from the phone through T3.
    public var phoneAccess: Bool
    /// Look for a newer build on public `main` (one anonymous request a day). Off = no requests.
    public var checkForUpdates: Bool

    public static let idleExitMinuteChoices = [5, 10, 30]
    public static let defaultIdleExitMinutes = ServerPlan.idleExitMs / 60_000

    public var idleExitMs: Int { idleExitMinutes * 60_000 }
    /// `T3K_IDLE_EXIT_MS` for the server the app starts: 0 means "never exit".
    public var serverIdleExitMs: Int { phoneAccess ? 0 : idleExitMs }

    public init(repoPath: String, nodePath: String, openBoardOnT3Launch: Bool,
                fullBoardIn: BoardTarget = .window, iconStyle: IconStyle = .both,
                idleExitMinutes: Int = AppConfig.defaultIdleExitMinutes,
                phoneAccess: Bool = false,
                checkForUpdates: Bool = true) {
        self.repoPath = repoPath
        self.nodePath = nodePath
        self.openBoardOnT3Launch = openBoardOnT3Launch
        self.fullBoardIn = fullBoardIn
        self.iconStyle = iconStyle
        self.idleExitMinutes = Self.idleExitMinuteChoices.contains(idleExitMinutes) ? idleExitMinutes : Self.defaultIdleExitMinutes
        self.phoneAccess = phoneAccess
        self.checkForUpdates = checkForUpdates
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func optional<T: Decodable>(_ type: T.Type, _ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(type, forKey: key)) ?? nil
        }
        self.init(
            repoPath: try c.decode(String.self, forKey: .repoPath),
            nodePath: try c.decode(String.self, forKey: .nodePath),
            openBoardOnT3Launch: optional(Bool.self, .openBoardOnT3Launch) ?? true,
            fullBoardIn: optional(String.self, .fullBoardIn).flatMap(BoardTarget.init(rawValue:)) ?? .window,
            iconStyle: optional(String.self, .iconStyle).flatMap(IconStyle.init(rawValue:)) ?? .both,
            idleExitMinutes: optional(Int.self, .idleExitMinutes) ?? Self.defaultIdleExitMinutes,
            phoneAccess: optional(Bool.self, .phoneAccess) ?? false,
            checkForUpdates: optional(Bool.self, .checkForUpdates) ?? true)
    }

    public static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/T3 Kanban/config.json")
    }

    public static func load(from url: URL) throws -> AppConfig {
        try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: url))
    }

    /// Writes all fields over the existing file and keeps keys this version does not know
    /// (written by a newer installer). A missing or corrupt file is replaced.
    public func save(to url: URL) throws {
        var object: [String: Any] = [:]
        if let data = try? Data(contentsOf: url),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            object = existing
        }
        let own = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        object.merge(own) { _, new in new }
        var out = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        out.append(0x0A)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try out.write(to: url, options: .atomic)
    }

    /// "v0.2.0 (3)" from the bundle's version strings; "dev" under `swift run`.
    public static func versionLabel(short: String?, build: String?) -> String {
        guard let short else { return "dev" }
        return build.map { "v\(short) (\($0))" } ?? "v\(short)"
    }

    /// Polish, user-facing problem description, or nil when the server can be started.
    public func validate(fileManager: FileManager = .default) -> String? {
        let server = URL(fileURLWithPath: repoPath).appendingPathComponent("server.js").path
        if !fileManager.fileExists(atPath: server) {
            return "Nie widzę server.js w \(repoPath) (dysk niepodłączony?)"
        }
        if !fileManager.isExecutableFile(atPath: nodePath) {
            return "Nie znaleziono node: \(nodePath)"
        }
        return nil
    }
}
