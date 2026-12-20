import XCTest
@testable import KanbanCore

final class IconStateTests: XCTestCase {
    struct Boom: Error {}
    func testZeroIsIdle() { XCTAssertEqual(IconState.from(.success(BoardCounts(answer: 0, react: 0))), .idle) }
    func testCounts() { XCTAssertEqual(IconState.from(.success(BoardCounts(answer: 2, react: 1))), .counts(answer: 2, react: 1)) }
    func testFailureIsOffline() { XCTAssertEqual(IconState.from(.failure(Boom())), .offline) }
}
