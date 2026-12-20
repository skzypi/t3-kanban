import XCTest
@testable import KanbanCore

final class ServerHealthTests: XCTestCase {
    func testAnyHTTPAnswerMeansRunning() {
        XCTAssertTrue(ServerHealth.isRunning(statusCode: 200))
        XCTAssertTrue(ServerHealth.isRunning(statusCode: 500))
        XCTAssertFalse(ServerHealth.isRunning(statusCode: nil))
    }
    func testErrorMessageFromServerPayload() {
        XCTAssertEqual(ServerHealth.problem(statusCode: 500, body: Data(#"{"error":"database is locked"}"#.utf8)),
                       "Tablica zwraca błąd: database is locked")
        XCTAssertEqual(ServerHealth.problem(statusCode: 403, body: Data("x".utf8)), "Tablica zwraca błąd: HTTP 403")
        XCTAssertNil(ServerHealth.problem(statusCode: 200, body: Data()))
    }
}
