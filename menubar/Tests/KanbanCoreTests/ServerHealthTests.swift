import XCTest
@testable import KanbanCore

final class ServerHealthTests: XCTestCase {
    func testAnyHTTPAnswerMeansRunning() {
        XCTAssertTrue(ServerHealth.isRunning(statusCode: 200))
        XCTAssertTrue(ServerHealth.isRunning(statusCode: 500))
        XCTAssertFalse(ServerHealth.isRunning(statusCode: nil))
    }
}
