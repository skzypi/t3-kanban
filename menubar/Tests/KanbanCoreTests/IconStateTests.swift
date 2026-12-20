import XCTest
@testable import KanbanCore

final class IconStateTests: XCTestCase {
    struct Boom: Error {}
    func testZeroIsIdle() { XCTAssertEqual(IconState.from(.success(BoardCounts(answer: 0, react: 0))), .idle) }
    func testCounts() { XCTAssertEqual(IconState.from(.success(BoardCounts(answer: 2, react: 1))), .counts(answer: 2, react: 1)) }
    func testFailureIsOffline() { XCTAssertEqual(IconState.from(.failure(Boom())), .offline) }

    func testBadgeBoth() {
        XCTAssertEqual(IconBadge.of(.counts(answer: 2, react: 1), style: .both), .counters(answer: 2, react: 1))
        XCTAssertEqual(IconBadge.of(.counts(answer: 0, react: 1), style: .both), .counters(answer: nil, react: 1))
        XCTAssertEqual(IconBadge.of(.counts(answer: 3, react: 0), style: .both), .counters(answer: 3, react: nil))
    }
    func testBadgeAnswerOnly() {
        XCTAssertEqual(IconBadge.of(.counts(answer: 2, react: 1), style: .answerOnly), .counters(answer: 2, react: nil))
        XCTAssertEqual(IconBadge.of(.counts(answer: 0, react: 4), style: .answerOnly), IconBadge.none)
    }
    func testBadgeDot() {
        XCTAssertEqual(IconBadge.of(.counts(answer: 2, react: 1), style: .dot), .dot(answer: true))
        XCTAssertEqual(IconBadge.of(.counts(answer: 0, react: 1), style: .dot), .dot(answer: false))
    }
    func testBadgeIdleAndOfflineShowNothing() {
        for style in IconStyle.allCases {
            XCTAssertEqual(IconBadge.of(.idle, style: style), IconBadge.none)
            XCTAssertEqual(IconBadge.of(.offline, style: style), IconBadge.none)
        }
    }
}
