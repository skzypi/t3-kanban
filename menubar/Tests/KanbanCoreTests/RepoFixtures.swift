import Foundation

/// Files shared with the Node side (`src/`, `test/fixtures/`), found relative to this source file.
enum RepoFixtures {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func url(_ relative: String) -> URL { root.appendingPathComponent(relative) }

    static func json(_ relative: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: url(relative)))
    }
}

import SQLite3

extension RepoFixtures {
    /// Builds `test/fixtures/t3-fixture.sql` into `<dir>/statev2.sqlite` and returns its path.
    static func makeFixtureDatabase(in dir: URL) throws -> String {
        let path = dir.appendingPathComponent("statev2.sqlite").path
        var db: OpaquePointer?
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw NSError(domain: "sqlite", code: 1) }
        defer { sqlite3_close(db) }
        let script = try String(contentsOf: url("test/fixtures/t3-fixture.sql"), encoding: .utf8)
        guard sqlite3_exec(db, script, nil, nil, nil) == SQLITE_OK else { throw NSError(domain: "sqlite", code: 2) }
        return path
    }

    static var fixtureNow: Date { ISO8601DateFormatter().date(from: "2026-06-01T00:00:00Z")! }
}
