import XCTest
@testable import KanbanCore

final class T3LaunchTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func testMatchesT3() {
        XCTAssertTrue(T3Launch.shouldOpenBoard(bundleID: "com.t3tools.t3code", enabled: true, lastOpened: nil, now: now))
    }
    func testOtherAppIgnored() {
        XCTAssertFalse(T3Launch.shouldOpenBoard(bundleID: "com.apple.Safari", enabled: true, lastOpened: nil, now: now))
        XCTAssertFalse(T3Launch.shouldOpenBoard(bundleID: nil, enabled: true, lastOpened: nil, now: now))
    }
    func testDisabled() {
        XCTAssertFalse(T3Launch.shouldOpenBoard(bundleID: T3Launch.bundleID, enabled: false, lastOpened: nil, now: now))
    }
    func testDebounce() {
        XCTAssertFalse(T3Launch.shouldOpenBoard(bundleID: T3Launch.bundleID, enabled: true, lastOpened: now.addingTimeInterval(-10), now: now))
        XCTAssertTrue(T3Launch.shouldOpenBoard(bundleID: T3Launch.bundleID, enabled: true, lastOpened: now.addingTimeInterval(-31), now: now))
    }
}
