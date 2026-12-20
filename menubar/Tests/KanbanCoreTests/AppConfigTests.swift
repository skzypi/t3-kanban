import XCTest
@testable import KanbanCore

final class AppConfigTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func testLoadDefaultsOpenBoardToTrue() throws {
        let file = dir.appendingPathComponent("config.json")
        try Data(#"{"repoPath":"/r","nodePath":"/n"}"#.utf8).write(to: file)
        XCTAssertEqual(try AppConfig.load(from: file), AppConfig(repoPath: "/r", nodePath: "/n", openBoardOnT3Launch: true))
    }
    func testLoadKeepsFalse() throws {
        let file = dir.appendingPathComponent("config.json")
        try Data(#"{"repoPath":"/r","nodePath":"/n","openBoardOnT3Launch":false}"#.utf8).write(to: file)
        XCTAssertFalse(try AppConfig.load(from: file).openBoardOnT3Launch)
    }
    func testValidateReportsMissingServerJs() {
        let err = AppConfig(repoPath: dir.path, nodePath: "/bin/sh", openBoardOnT3Launch: true).validate()
        XCTAssertEqual(err, "Nie widzę server.js w \(dir.path) (dysk niepodłączony?)")
    }
    func testValidateReportsMissingNode() throws {
        try Data().write(to: dir.appendingPathComponent("server.js"))
        let err = AppConfig(repoPath: dir.path, nodePath: "/nope/node", openBoardOnT3Launch: true).validate()
        XCTAssertEqual(err, "Nie znaleziono node: /nope/node")
    }
    func testValidConfigHasNoError() throws {
        try Data().write(to: dir.appendingPathComponent("server.js"))
        XCTAssertNil(AppConfig(repoPath: dir.path, nodePath: "/bin/sh", openBoardOnT3Launch: true).validate())
    }
    func testFileURLLocation() {
        XCTAssertTrue(AppConfig.fileURL.path.hasSuffix("Library/Application Support/T3 Kanban/config.json"))
    }

    // MARK: TASK-2007 settings

    private func write(_ json: String) throws -> URL {
        let file = dir.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: file)
        return file
    }

    func testOldFileGetsDefaults() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n"}"#))
        XCTAssertEqual(c.fullBoardIn, .window)
        XCTAssertEqual(c.iconStyle, .both)
        XCTAssertEqual(c.idleExitMinutes, 10)
        XCTAssertEqual(c.idleExitMs, 600_000)
        XCTAssertFalse(c.phoneAccess)
        XCTAssertTrue(c.checkForUpdates)
    }
    func testCheckForUpdatesInvalidFallsBackToTrue() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n","checkForUpdates":"no"}"#))
        XCTAssertTrue(c.checkForUpdates)
    }
    func testCheckForUpdatesFalseRoundTrips() throws {
        let file = try write(#"{"repoPath":"/r","nodePath":"/n"}"#)
        var c = try AppConfig.load(from: file)
        c.checkForUpdates = false
        try c.save(to: file)
        XCTAssertFalse(try AppConfig.load(from: file).checkForUpdates)
    }
    func testReadsPhoneAccess() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n","phoneAccess":true}"#))
        XCTAssertTrue(c.phoneAccess)
    }
    func testServerIdleExitMsFollowsPhoneAccess() {
        var c = AppConfig(repoPath: "/r", nodePath: "/n", openBoardOnT3Launch: true, idleExitMinutes: 5)
        XCTAssertEqual(c.serverIdleExitMs, 300_000)
        c.phoneAccess = true
        XCTAssertEqual(c.serverIdleExitMs, 0)
    }
    func testUnknownValuesFallBack() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n","fullBoardIn":"tab","iconStyle":"huge","idleExitMinutes":7}"#))
        XCTAssertEqual(c.fullBoardIn, .window)
        XCTAssertEqual(c.iconStyle, .both)
        XCTAssertEqual(c.idleExitMinutes, 10)
    }
    func testWrongTypesFallBack() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n","fullBoardIn":1,"iconStyle":null,"idleExitMinutes":"5","phoneAccess":"yes"}"#))
        XCTAssertEqual(c, AppConfig(repoPath: "/r", nodePath: "/n", openBoardOnT3Launch: true))
    }
    func testReadsNewFields() throws {
        let c = try AppConfig.load(from: write(#"{"repoPath":"/r","nodePath":"/n","fullBoardIn":"browser","iconStyle":"dot","idleExitMinutes":30}"#))
        XCTAssertEqual(c.fullBoardIn, .browser)
        XCTAssertEqual(c.iconStyle, .dot)
        XCTAssertEqual(c.idleExitMinutes, 30)
        XCTAssertEqual(c.idleExitMs, 1_800_000)
    }
    func testIdleChoices() { XCTAssertEqual(AppConfig.idleExitMinuteChoices, [5, 10, 30]) }
    func testSaveRoundTripsAndKeepsUnknownKeys() throws {
        let file = try write(#"{"repoPath":"/old","nodePath":"/n","future":1}"#)
        let c = AppConfig(repoPath: "/r \"q\"", nodePath: "/n", openBoardOnT3Launch: false,
                          fullBoardIn: .browser, iconStyle: .answerOnly, idleExitMinutes: 5,
                          phoneAccess: true)
        try c.save(to: file)
        XCTAssertEqual(try AppConfig.load(from: file), c)
        XCTAssertTrue(try AppConfig.load(from: file).phoneAccess)
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        XCTAssertEqual(raw?["future"] as? Int, 1)
        XCTAssertEqual(raw?["iconStyle"] as? String, "answerOnly")
    }
    func testSaveOverCorruptOrMissingFile() throws {
        let c = AppConfig(repoPath: "/r", nodePath: "/n", openBoardOnT3Launch: true)
        let corrupt = try write("{")
        try c.save(to: corrupt)
        XCTAssertEqual(try AppConfig.load(from: corrupt), c)
        let missing = dir.appendingPathComponent("new.json")
        try c.save(to: missing)
        XCTAssertEqual(try AppConfig.load(from: missing), c)
    }
    func testVersionLabel() {
        XCTAssertEqual(AppConfig.versionLabel(short: "0.2.0", build: "3"), "v0.2.0 (3)")
        XCTAssertEqual(AppConfig.versionLabel(short: "0.2.0", build: nil), "v0.2.0")
        XCTAssertEqual(AppConfig.versionLabel(short: nil, build: nil), "dev")
    }
}
