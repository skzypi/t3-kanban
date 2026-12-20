import Foundation

/// The background update process: values reach the script only through the environment.
public struct UpdateCommand: Equatable, Sendable {
    public let executable: String
    public let arguments: [String]
    public let environment: [String: String]

    public static let defaultURL = "https://raw.githubusercontent.com/skzypi/t3-kanban/main/install.sh"
    static let script = "curl -fsSL -o \"$T3K_TMP\" \"$T3K_URL\" && zsh \"$T3K_TMP\""
    static let systemPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    public static func make(nodePath: String, baseEnv: [String: String], tmpFile: String) -> UpdateCommand {
        var env = baseEnv
        env["T3K_SKIP_OPEN"] = nil
        let override = baseEnv["T3K_UPDATE_URL"] ?? ""
        env["T3K_URL"] = override.isEmpty ? defaultURL : override
        env["T3K_TMP"] = tmpFile
        let nodeDir = nodePath.contains("/") ? (nodePath as NSString).deletingLastPathComponent : ""
        env["PATH"] = nodeDir.isEmpty ? systemPath : "\(nodeDir):\(systemPath)"
        return UpdateCommand(executable: "/bin/zsh", arguments: ["-c", script], environment: env)
    }

    public static func logURL(home: URL) -> URL {
        home.appendingPathComponent("Library/Logs/T3 Kanban/update.log")
    }

    public static func shouldTruncateLog(size: Int) -> Bool { size > UpdatePolicy.logLimit }

    public static func logHeader(date: Date) -> String {
        "=== T3 Kanban update \(ISO8601DateFormatter().string(from: date)) ===\n"
    }
}
