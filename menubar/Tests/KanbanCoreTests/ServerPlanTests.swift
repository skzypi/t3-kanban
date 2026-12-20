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
}
