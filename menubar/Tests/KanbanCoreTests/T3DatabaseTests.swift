import XCTest
import SQLite3
@testable import KanbanCore

/// Builds throwaway databases from `test/fixtures/t3-fixture.sql` (never the real T3 database).
final class T3DatabaseTests: XCTestCase {
    private var dir: URL!
    private var path: String { dir.appendingPathComponent("statev2.sqlite").path }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("t3 db ż-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func sql() throws -> String { try String(contentsOf: RepoFixtures.url("src/threads.sql"), encoding: .utf8) }
    private func fixtureScript() throws -> String { try String(contentsOf: RepoFixtures.url("test/fixtures/t3-fixture.sql"), encoding: .utf8) }
    private var fixtureNow: Date { ISO8601DateFormatter().date(from: "2026-06-01T00:00:00Z")! }

    /// Opens a read-write connection like T3 does; the caller closes it.
    private func openWriter(wal: Bool) throws -> OpaquePointer {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        if wal { try exec(db!, "PRAGMA journal_mode=WAL;") }
        try exec(db!, fixtureScript())
        return db!
    }

    private func exec(_ db: OpaquePointer, _ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            defer { sqlite3_free(err) }
            throw NSError(domain: "sqlite", code: 1, userInfo: [NSLocalizedDescriptionKey: String(cString: err!)])
        }
    }

    func testReadsWALDatabaseWhileWriterIsOpen() throws {
        let writer = try openWriter(wal: true)
        defer { sqlite3_close(writer) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: path + "-wal"))
        // An open, uncommitted write must stay invisible.
        try exec(writer, "BEGIN; INSERT INTO orchestration_v2_projection_threads VALUES ('uncommitted','p1','x','','',NULL,NULL,'{}');")
        let ids = try T3Database.readThreads(dbPath: path, sql: sql(), now: fixtureNow).map(\.id)
        XCTAssertTrue(ids.contains("a"))
        XCTAssertFalse(ids.contains("uncommitted"))
        try exec(writer, "COMMIT;")
        XCTAssertTrue(try T3Database.readThreads(dbPath: path, sql: sql(), now: fixtureNow).map(\.id).contains("uncommitted"))
    }

    func testReadsAfterWriterClosedCleanly() throws {
        let writer = try openWriter(wal: true)
        try exec(writer, "PRAGMA wal_checkpoint(TRUNCATE);")
        sqlite3_close(writer)
        // Apple's SQLite may keep empty -wal/-shm files; remove them to get "T3 not running".
        for suffix in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
        XCTAssertEqual(try T3Database.readThreads(dbPath: path, sql: sql(), now: fixtureNow).count, 9)
        // Reading never creates files next to T3's database.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["statev2.sqlite"])
    }

    func testMissingDatabaseThrowsAndIsNotCreated() throws {
        XCTAssertThrowsError(try T3Database.readThreads(dbPath: path, sql: sql(), now: fixtureNow)) {
            guard case T3DatabaseError.open = $0 else { return XCTFail("expected .open, got \($0)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testBadQueryThrowsQueryError() throws {
        sqlite3_close(try openWriter(wal: false))
        XCTAssertThrowsError(try T3Database.readThreads(dbPath: path, sql: "SELECT nope FROM nowhere", now: fixtureNow)) {
            guard case T3DatabaseError.query = $0 else { return XCTFail("expected .query, got \($0)") }
        }
    }

    func testSharedFixtureMatchesExpected() throws {
        sqlite3_close(try openWriter(wal: false))
        let expected = try XCTUnwrap(RepoFixtures.json("test/fixtures/t3-fixture.expected.json") as? [String: Any])
        let now = try XCTUnwrap(ISO8601DateFormatter.withFraction.date(from: expected["now"] as! String))
        let got = try T3Database.readThreads(dbPath: path, sql: sql(), now: now).sorted { $0.id < $1.id }
        let want = (expected["threads"] as! [[String: Any]]).map {
            T3Thread(id: $0["id"] as! String, projectId: $0["projectId"] as! String, projectName: $0["projectName"] as! String,
                     settled: $0["settled"] as! Bool, snoozed: $0["snoozed"] as! Bool, pendingRequest: $0["pendingRequest"] as! Bool,
                     runStatus: $0["runStatus"] as? String, lastAssistantText: $0["lastAssistantText"] as? String,
                     round: $0["round"] as? String)
        }
        XCTAssertEqual(got, want)
    }
}

private extension ISO8601DateFormatter {
    static var withFraction: ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }
}
