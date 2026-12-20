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

    func testFailedAttemptDoesNotSuppressNext() {
        var gate = T3LaunchGate()
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now))
        gate.finish(opened: false, now: now)
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now.addingTimeInterval(5)))
    }
    func testSuccessfulOpenSuppressesWithin30s() {
        var gate = T3LaunchGate()
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now))
        gate.finish(opened: true, now: now)
        XCTAssertFalse(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now.addingTimeInterval(10)))
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now.addingTimeInterval(31)))
    }
    func testAttemptInFlightSuppressesParallelLaunch() {
        var gate = T3LaunchGate()
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now))
        XCTAssertFalse(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now.addingTimeInterval(1)))
    }
    func testGateIgnoresOtherAppsAndDisabled() {
        var gate = T3LaunchGate()
        XCTAssertFalse(gate.begin(bundleID: "com.apple.Safari", enabled: true, now: now))
        XCTAssertFalse(gate.begin(bundleID: T3Launch.bundleID, enabled: false, now: now))
        XCTAssertTrue(gate.begin(bundleID: T3Launch.bundleID, enabled: true, now: now))
    }
}
