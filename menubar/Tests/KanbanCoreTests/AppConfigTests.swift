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
}
