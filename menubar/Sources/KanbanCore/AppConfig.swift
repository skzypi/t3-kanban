import Foundation

/// Paths written by `install.sh` (apps started by LaunchServices get no shell PATH).
public struct AppConfig: Codable, Equatable, Sendable {
    public var repoPath: String
    public var nodePath: String
    /// Open the board in the browser when T3 Code starts.
    public var openBoardOnT3Launch: Bool

    public init(repoPath: String, nodePath: String, openBoardOnT3Launch: Bool) {
        self.repoPath = repoPath
        self.nodePath = nodePath
        self.openBoardOnT3Launch = openBoardOnT3Launch
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        repoPath = try c.decode(String.self, forKey: .repoPath)
        nodePath = try c.decode(String.self, forKey: .nodePath)
        openBoardOnT3Launch = try c.decodeIfPresent(Bool.self, forKey: .openBoardOnT3Launch) ?? true
    }

    public static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/T3 Kanban/config.json")
    }

    public static func load(from url: URL) throws -> AppConfig {
        try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: url))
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
