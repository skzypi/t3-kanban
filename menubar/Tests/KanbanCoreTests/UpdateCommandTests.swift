import XCTest
@testable import KanbanCore

final class UpdateCommandTests: XCTestCase {
    private let script = "curl -fsSL -o \"$T3K_TMP\" \"$T3K_URL\" && zsh \"$T3K_TMP\""

    func testMakeBuildsZshCommand() {
        let c = UpdateCommand.make(nodePath: "/opt/x/bin/node", baseEnv: ["HOME": "/h"], tmpFile: "/tmp/u.sh")
        XCTAssertEqual(c.executable, "/bin/zsh")
        XCTAssertEqual(c.arguments, ["-c", script])
        XCTAssertEqual(c.environment["T3K_URL"], UpdateCommand.defaultURL)
        XCTAssertEqual(c.environment["T3K_TMP"], "/tmp/u.sh")
        XCTAssertEqual(c.environment["HOME"], "/h")
    }

    func testPathStartsWithNodeDirAndEndsWithSystemDirs() {
        let c = UpdateCommand.make(nodePath: "/opt/x/bin/node", baseEnv: ["PATH": "/weird"], tmpFile: "/t")
        let path = c.environment["PATH"] ?? ""
        XCTAssertTrue(path.hasPrefix("/opt/x/bin:"))
        XCTAssertTrue(path.hasSuffix("/usr/sbin:/sbin"))
        XCTAssertFalse(path.contains("/weird"))
    }

    func testPlainNodeNameOmitsLeadingDir() {
        let c = UpdateCommand.make(nodePath: "node", baseEnv: [:], tmpFile: "/t")
        XCTAssertEqual(c.environment["PATH"], "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin")
    }

    func testSkipOpenRemoved() {
        let c = UpdateCommand.make(nodePath: "/n/node", baseEnv: ["T3K_SKIP_OPEN": "1"], tmpFile: "/t")
        XCTAssertNil(c.environment["T3K_SKIP_OPEN"])
    }

    func testEnvOverridesURL() {
        let c = UpdateCommand.make(nodePath: "/n/node", baseEnv: ["T3K_UPDATE_URL": "http://x/i.sh"], tmpFile: "/t")
        XCTAssertEqual(c.environment["T3K_URL"], "http://x/i.sh")
        let e = UpdateCommand.make(nodePath: "/n/node", baseEnv: ["T3K_UPDATE_URL": ""], tmpFile: "/t")
        XCTAssertEqual(e.environment["T3K_URL"], UpdateCommand.defaultURL)
    }

    func testLogURL() {
        let url = UpdateCommand.logURL(home: URL(fileURLWithPath: "/Users/a"))
        XCTAssertEqual(url.path, "/Users/a/Library/Logs/T3 Kanban/update.log")
    }

    func testTruncateOnlyAboveLimit() {
        XCTAssertFalse(UpdateCommand.shouldTruncateLog(size: 1_048_576))
        XCTAssertTrue(UpdateCommand.shouldTruncateLog(size: 1_048_577))
        XCTAssertFalse(UpdateCommand.shouldTruncateLog(size: 0))
    }

    func testLogHeader() {
        let h = UpdateCommand.logHeader(date: Date(timeIntervalSince1970: 1_766_224_800))
        XCTAssertEqual(h, "=== T3 Kanban update 2025-12-20T10:00:00Z ===\n")
    }
}
