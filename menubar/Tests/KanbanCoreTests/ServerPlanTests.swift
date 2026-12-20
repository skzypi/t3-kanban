import XCTest
@testable import KanbanCore

final class ServerPlanTests: XCTestCase {
    func testHealthCheck() {
        XCTAssertEqual(ServerPlan.onHealthCheck(healthy: false, ownsRunningProcess: false), .start)
        XCTAssertEqual(ServerPlan.onHealthCheck(healthy: false, ownsRunningProcess: true), .none)
        XCTAssertEqual(ServerPlan.onHealthCheck(healthy: true, ownsRunningProcess: false), .none)
        XCTAssertEqual(ServerPlan.onHealthCheck(healthy: true, ownsRunningProcess: true), .none)
    }
    func testQuitStopsOnlyOwned() {
        XCTAssertTrue(ServerPlan.onQuit(ownsRunningProcess: true))
        XCTAssertFalse(ServerPlan.onQuit(ownsRunningProcess: false))
    }
    func testRestart() {
        XCTAssertEqual(ServerPlan.onRestart(healthy: true, ownsRunningProcess: true), .restartOwned)
        XCTAssertEqual(ServerPlan.onRestart(healthy: false, ownsRunningProcess: true), .restartOwned)
        XCTAssertEqual(ServerPlan.onRestart(healthy: true, ownsRunningProcess: false), .reloadOnly)
        XCTAssertEqual(ServerPlan.onRestart(healthy: false, ownsRunningProcess: false), .start)
    }

    func testKeepAliveStartsWhenDown() {
        XCTAssertTrue(ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: false))
    }
    func testKeepAliveLeavesHealthyAlone() {
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: true, healthy: true, ownsRunningProcess: false))
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: true)) // still booting
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: false, healthy: false, ownsRunningProcess: false))
    }
    func testKeepAliveFirstStartsAreImmediate() {
        let now = Date()
        for failed in 0..<ServerPlan.fastStartAttempts {
            XCTAssertTrue(ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: false,
                                               failedStarts: failed, lastStart: now.addingTimeInterval(-5), now: now))
        }
    }
    func testKeepAliveBacksOffAfterRepeatedFailures() {
        let now = Date()
        func run(_ ago: TimeInterval) -> Bool {
            ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: false,
                                 failedStarts: 3, lastStart: now.addingTimeInterval(-ago), now: now)
        }
        XCTAssertFalse(run(5))
        XCTAssertFalse(run(59))
        XCTAssertTrue(run(60))
        XCTAssertTrue(ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: false,
                                           failedStarts: 9, lastStart: nil, now: now))
    }
    func testKeepAliveBackOffNeverOverridesOtherRules() {
        let now = Date()
        let old = now.addingTimeInterval(-600)
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: true, healthy: true, ownsRunningProcess: false,
                                            failedStarts: 5, lastStart: old, now: now))
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: true, healthy: false, ownsRunningProcess: true,
                                            failedStarts: 5, lastStart: old, now: now))
        XCTAssertFalse(ServerPlan.keepAlive(phoneAccess: false, healthy: false, ownsRunningProcess: false,
                                            failedStarts: 5, lastStart: old, now: now))
    }
    func testFailedStartsResetOnlyAfterStayingHealthy() {
        let now = Date()
        func reset(_ healthy: Bool, _ ago: TimeInterval?) -> Bool {
            ServerPlan.resetsFailedStarts(healthy: healthy, lastStart: ago.map { now.addingTimeInterval(-$0) }, now: now)
        }
        XCTAssertFalse(reset(false, nil))
        XCTAssertFalse(reset(false, 600))
        XCTAssertTrue(reset(true, nil))   // healthy with no keep-alive start yet (e.g. started by hand)
        XCTAssertFalse(reset(true, 5))    // answered once, may still crash right after
        XCTAssertFalse(reset(true, 29))
        XCTAssertTrue(reset(true, ServerPlan.healthyResetAfter))
    }
    func testPhoneAccessChangeRestartsOwned() {
        XCTAssertEqual(ServerPlan.onPhoneAccessChange(on: true, ownsRunningProcess: true), .restartOwned)
        XCTAssertEqual(ServerPlan.onPhoneAccessChange(on: false, ownsRunningProcess: true), .restartOwned)
        XCTAssertEqual(ServerPlan.onPhoneAccessChange(on: true, ownsRunningProcess: false), .start)
        XCTAssertEqual(ServerPlan.onPhoneAccessChange(on: false, ownsRunningProcess: false), .none)
    }

    func testParsePid() {
        XCTAssertEqual(ServerPlan.parsePid("1234\n"), 1234)
        XCTAssertEqual(ServerPlan.parsePid(" 42 "), 42)
        XCTAssertNil(ServerPlan.parsePid(nil))
        XCTAssertNil(ServerPlan.parsePid(""))
        XCTAssertNil(ServerPlan.parsePid("abc"))
        XCTAssertNil(ServerPlan.parsePid("-5"))
        XCTAssertNil(ServerPlan.parsePid("1"))
    }
    func testOurServerCommand() {
        XCTAssertTrue(ServerPlan.isOurServerCommand("/opt/homebrew/bin/node --no-warnings server.js"))
        XCTAssertTrue(ServerPlan.isOurServerCommand("node server.js"))
        XCTAssertTrue(ServerPlan.isOurServerCommand("/usr/local/bin/node /x/y/server.js"))
        XCTAssertFalse(ServerPlan.isOurServerCommand("/usr/bin/vim server.js"))
        XCTAssertFalse(ServerPlan.isOurServerCommand("/opt/homebrew/bin/node other.js"))
        XCTAssertFalse(ServerPlan.isOurServerCommand("/opt/homebrew/bin/node"))
        XCTAssertFalse(ServerPlan.isOurServerCommand(nil))
    }
    func testPidFileDecision() {
        let cmd = "/opt/homebrew/bin/node --no-warnings server.js"
        XCTAssertEqual(ServerPlan.onPidFile(contents: "99\n", isAlive: true, commandLine: cmd), .adopt(99))
        XCTAssertEqual(ServerPlan.onPidFile(contents: "99\n", isAlive: false, commandLine: cmd), .discard)
        XCTAssertEqual(ServerPlan.onPidFile(contents: "99\n", isAlive: true, commandLine: "/bin/zsh -l"), .discard)
        XCTAssertEqual(ServerPlan.onPidFile(contents: "99\n", isAlive: true, commandLine: nil), .discard)
        XCTAssertEqual(ServerPlan.onPidFile(contents: "junk", isAlive: true, commandLine: cmd), .discard)
        XCTAssertEqual(ServerPlan.onPidFile(contents: nil, isAlive: true, commandLine: cmd), .discard)
    }
    func testExitMessage() {
        XCTAssertNil(ServerPlan.exitMessage(code: 0, logPath: "/l/server.log"), "idle exit is normal")
        let m = ServerPlan.exitMessage(code: 1, logPath: "/l/server.log")
        XCTAssertTrue(m?.contains("kod 1") == true && m?.contains("/l/server.log") == true, m ?? "nil")
    }
    func testIdleExitIsTenMinutes() { XCTAssertEqual(ServerPlan.idleExitMs, 600_000) }
}
