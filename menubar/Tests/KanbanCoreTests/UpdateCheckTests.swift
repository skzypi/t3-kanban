import XCTest
@testable import KanbanCore

final class UpdateCheckTests: XCTestCase {
    private func plist(_ entries: [String: Any]) -> Data {
        try! PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
    }

    func testParseValidPlist() throws {
        let data = plist(["CFBundleShortVersionString": "0.4.0", "CFBundleVersion": "4"])
        XCTAssertEqual(try ReleaseInfo.parse(plist: data), ReleaseInfo(short: "0.4.0", build: 4))
    }
    func testParseMissingShortUsesBuild() throws {
        let data = plist(["CFBundleVersion": "7"])
        XCTAssertEqual(try ReleaseInfo.parse(plist: data), ReleaseInfo(short: "7", build: 7))
    }
    func testParseRejectsBadBuild() {
        for bad: Any? in ["abc", "0", "-1", "", nil] {
            var e: [String: Any] = ["CFBundleShortVersionString": "0.4.0"]
            if let bad { e["CFBundleVersion"] = bad }
            XCTAssertThrowsError(try ReleaseInfo.parse(plist: plist(e)), "\(String(describing: bad))") {
                XCTAssertEqual($0 as? UpdateCheckError, .badBuild)
            }
        }
        XCTAssertThrowsError(try ReleaseInfo.parse(plist: Data("not a plist".utf8))) {
            XCTAssertEqual($0 as? UpdateCheckError, .badPlist)
        }
        // A plist whose root is not a dictionary is not a bundle plist either.
        XCTAssertThrowsError(try ReleaseInfo.parse(plist: try! PropertyListSerialization.data(fromPropertyList: ["a"], format: .xml, options: 0))) {
            XCTAssertEqual($0 as? UpdateCheckError, .badPlist)
        }
    }
    func testRequestIsAnonymous() {
        let r = UpdateRequest.make()
        XCTAssertEqual(r.url, UpdateRequest.url)
        XCTAssertEqual(UpdateRequest.url.absoluteString,
                       "https://raw.githubusercontent.com/skzypi/t3-kanban/main/menubar/Resources/Info.plist")
        XCTAssertNil(r.url?.query)
        XCTAssertEqual(r.httpMethod, "GET")
        XCTAssertEqual(r.allHTTPHeaderFields, ["User-Agent": "T3Kanban"])
        XCTAssertEqual(r.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(r.timeoutInterval, 15)
        XCTAssertFalse(r.httpShouldHandleCookies)
    }
}
