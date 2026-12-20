import XCTest
@testable import KanbanCore

final class BoardCountsTests: XCTestCase {
    func testSumsProjects() throws {
        let json = #"{"projects":[{"id":"a","counts":{"answer":1,"react":2,"progress":0,"todo":0}},{"id":"b","counts":{"answer":2,"react":0,"progress":4,"todo":1}}],"cards":[]}"#
        XCTAssertEqual(try BoardCounts.parse(Data(json.utf8)), BoardCounts(answer: 3, react: 2))
    }
    func testErrorPayloadThrows() {
        XCTAssertThrowsError(try BoardCounts.parse(Data(#"{"error":"database is locked"}"#.utf8)))
    }
    func testGarbageThrows() {
        XCTAssertThrowsError(try BoardCounts.parse(Data("<html>".utf8)))
    }
}
