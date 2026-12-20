import XCTest
@testable import KanbanCore

final class LinkPolicyTests: XCTestCase {
    func check(_ s: String, _ expected: Bool, line: UInt = #line) {
        XCTAssertEqual(LinkPolicy.isBoard(URL(string: s)!), expected, s, line: line)
    }
    func testBoardUrlsStayInside() {
        check("http://localhost:3780/?view=compact", true)
        check("http://127.0.0.1:3780/", true)
        check("about:blank", true)
    }
    func testEverythingElseGoesToBrowser() {
        check("http://127.0.0.1:3773/env/thread", false)
        check("https://fonts.googleapis.com/x", false)
        check("https://localhost:3780/", false)
        check("http://localhost/", false)
    }
}
