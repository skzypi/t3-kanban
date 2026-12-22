import XCTest
@testable import KanbanCore

final class LocalBoardTests: XCTestCase {
    private var dir: URL!
    private var movesURL: URL { dir.appendingPathComponent("overrides.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("local board-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func rules() throws -> ColumnRules { try ColumnRules.load(from: RepoFixtures.url("src/column-rules.json")) }
    private func thread(_ id: String, run: String? = "completed", text: String? = "Gotowe.", snoozed: Bool = false) -> T3Thread {
        T3Thread(id: id, projectId: "p", projectName: "P", settled: false, snoozed: snoozed, pendingRequest: false, runStatus: run, lastAssistantText: text)
    }

    func testSnoozedCardsAreNotCounted() throws {
        let threads = [thread("a"), thread("b", text: "Czy?"), thread("c", snoozed: true), thread("d", text: "Który?", snoozed: true)]
        XCTAssertEqual(LocalBoard.counts(threads: threads, rules: try rules(), moves: [:]), BoardCounts(answer: 1, react: 1))
    }

    func testManualMoveCountsOnlyWhileAutoColumnUnchanged() throws {
        let moves = ["a": ManualMove(column: "answer", autoColumnAtMove: "react"),
                     "b": ManualMove(column: "answer", autoColumnAtMove: "progress")]
        let threads = [thread("a"), thread("b")]
        XCTAssertEqual(LocalBoard.counts(threads: threads, rules: try rules(), moves: moves), BoardCounts(answer: 1, react: 1))
    }

    func testLoadMovesReadsNodeFormat() throws {
        try #"{"a":{"column":"answer","autoColumnAtMove":"react","round":"3:","at":1700000000000},"old":{"column":"done","autoColumnAtMove":"todo"}}"#
            .write(to: movesURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(LocalBoard.loadMoves(from: movesURL), [
            "a": ManualMove(column: "answer", autoColumnAtMove: "react", round: "3:"),
            "old": ManualMove(column: "done", autoColumnAtMove: "todo"),
        ])
    }

    func testLoadMovesNeverTouchesABrokenFile() throws {
        XCTAssertEqual(LocalBoard.loadMoves(from: movesURL), [:])
        for broken in ["{not json", "[1,2]", #"{"a":{"column":1}}"#] {
            try broken.write(to: movesURL, atomically: true, encoding: .utf8)
            XCTAssertEqual(LocalBoard.loadMoves(from: movesURL), [:], broken)
            XCTAssertEqual(try String(contentsOf: movesURL, encoding: .utf8), broken)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["overrides.json"])
    }

    /// Fixture: a=react, orphan=answer (pending), pl=answer ("potwierdź"), reopened=progress, woke=react, snoozed skipped.
    func testReadCountsTheSharedFixture() throws {
        let db = try RepoFixtures.makeFixtureDatabase(in: dir)
        let repo = RepoFixtures.root.path
        XCTAssertEqual(LocalBoard.read(repoPath: repo, dbPath: db, movesURL: movesURL, now: RepoFixtures.fixtureNow),
                       .success(BoardCounts(answer: 2, react: 2)))
        try #"{"woke":{"column":"answer","autoColumnAtMove":"react","at":1}}"#.write(to: movesURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(LocalBoard.read(repoPath: repo, dbPath: db, movesURL: movesURL, now: RepoFixtures.fixtureNow),
                       .success(BoardCounts(answer: 3, react: 1)))
        // The same move made in an earlier round no longer applies.
        try #"{"woke":{"column":"answer","autoColumnAtMove":"react","round":"0:","at":1}}"#.write(to: movesURL, atomically: true, encoding: .utf8)
        XCTAssertEqual(LocalBoard.read(repoPath: repo, dbPath: db, movesURL: movesURL, now: RepoFixtures.fixtureNow),
                       .success(BoardCounts(answer: 2, react: 2)))
    }

    func testReadExplainsProblemsInPolish() throws {
        let db = try RepoFixtures.makeFixtureDatabase(in: dir)
        guard case .failure(let noRepo) = LocalBoard.read(repoPath: dir.path, dbPath: db, movesURL: movesURL, now: Date()) else {
            return XCTFail("expected failure")
        }
        XCTAssertTrue(noRepo.message.contains("threads.sql"), noRepo.message)
        guard case .failure(let noDB) = LocalBoard.read(repoPath: RepoFixtures.root.path, dbPath: dir.appendingPathComponent("none.sqlite").path,
                                                        movesURL: movesURL, now: Date()) else { return XCTFail("expected failure") }
        XCTAssertTrue(noDB.message.hasPrefix("Nie mogę odczytać bazy T3"), noDB.message)
    }

    func testDefaultDatabasePath() {
        XCTAssertEqual(LocalBoard.defaultDBPath(environment: ["T3_USERDATA": "/x/userdata"], home: URL(fileURLWithPath: "/h")), "/x/userdata/statev2.sqlite")
        XCTAssertEqual(LocalBoard.defaultDBPath(environment: [:], home: URL(fileURLWithPath: "/h")), "/h/.t3/userdata/statev2.sqlite")
    }
}
