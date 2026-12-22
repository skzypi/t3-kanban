import Foundation
import SQLite3

/// One visible T3 thread, mapped exactly like `readThreads` in `src/t3data.js`.
public struct T3Thread: Equatable, Sendable {
    public let id: String
    public let projectId: String
    public let projectName: String
    public let settled: Bool
    public let snoozed: Bool
    public let pendingRequest: Bool
    public let runStatus: String?
    public let lastAssistantText: String?
    /// Changes with every new run or open request (see `threads.sql`); limits a manual move to one round.
    public let round: String?

    public init(id: String, projectId: String, projectName: String, settled: Bool, snoozed: Bool,
                pendingRequest: Bool, runStatus: String?, lastAssistantText: String?, round: String? = nil) {
        self.id = id
        self.projectId = projectId
        self.projectName = projectName
        self.settled = settled
        self.snoozed = snoozed
        self.pendingRequest = pendingRequest
        self.runStatus = runStatus
        self.lastAssistantText = lastAssistantText
        self.round = round
    }

    public var state: ThreadState {
        ThreadState(settled: settled, pendingRequest: pendingRequest, runStatus: runStatus, lastAssistantText: lastAssistantText)
    }
}

public enum T3DatabaseError: Error, Equatable {
    case open(String)
    case query(String)
}

/// Read-only access to T3's `statev2.sqlite`. The query itself is `src/threads.sql` (shared with Node).
public enum T3Database {
    static let busyTimeoutMs: Int32 = 2000
    static let doneWindow: TimeInterval = 7 * 24 * 60 * 60

    /// Opens a fresh read-only connection per call, so no read snapshot of the WAL is held between polls.
    ///
    /// While T3 runs, its `-shm` file exists and a normal read-only open works. When T3 is closed the
    /// `-shm` file may be gone, and Apple's SQLite will not create it for a read-only connection
    /// ("unable to open database file"). Then nothing writes the database, so it is read as immutable
    /// (no locks, no `-shm`); nothing is ever created next to T3's files.
    public static func readThreads(dbPath: String, sql: String, now: Date) throws -> [T3Thread] {
        do {
            return try readThreads(open: dbPath, flags: SQLITE_OPEN_READONLY, sql: sql, now: now)
        } catch T3DatabaseError.query(let message) where !FileManager.default.fileExists(atPath: dbPath + "-shm") {
            guard FileManager.default.fileExists(atPath: dbPath) else { throw T3DatabaseError.query(message) }
            var url = URLComponents(url: URL(fileURLWithPath: dbPath), resolvingAgainstBaseURL: false)!
            url.queryItems = [URLQueryItem(name: "immutable", value: "1")]
            return try readThreads(open: url.string!, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, sql: sql, now: now)
        }
    }

    private static func readThreads(open target: String, flags: Int32, sql: String, now: Date) throws -> [T3Thread] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(target, &db, flags, nil) == SQLITE_OK, let db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "out of memory"
            sqlite3_close(db)
            throw T3DatabaseError.open(message)
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, busyTimeoutMs)

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw T3DatabaseError.query(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }

        var index: [String: Int32] = [:]
        for i in 0..<sqlite3_column_count(stmt) { index[String(cString: sqlite3_column_name(stmt, i))] = i }
        let text = { (name: String) -> String? in
            guard let i = index[name], sqlite3_column_type(stmt, i) != SQLITE_NULL,
                  let c = sqlite3_column_text(stmt, i) else { return nil }
            return String(cString: c)
        }
        let int = { (name: String) -> Int64? in
            guard let i = index[name], sqlite3_column_type(stmt, i) == SQLITE_INTEGER else { return nil }
            return sqlite3_column_int64(stmt, i)
        }

        var threads: [T3Thread] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw T3DatabaseError.query(String(cString: sqlite3_errmsg(db))) }
            let settledAt = text("settledAt")
            let override = int("settledOverride")
            let settled = override == 1 || (override != 0 && settledAt != nil)
            if settled, let at = settledAt.flatMap(parseDate), now.timeIntervalSince(at) > doneWindow { continue }
            threads.append(T3Thread(
                id: text("id") ?? "",
                projectId: text("projectId") ?? "",
                projectName: text("projectName") ?? "",
                settled: settled,
                snoozed: text("snoozedUntil").flatMap(parseDate).map { $0 > now } ?? false,
                pendingRequest: int("pendingRequest") == 1,
                runStatus: text("runStatus"),
                lastAssistantText: text("lastAssistantText"),
                round: text("round")
            ))
        }
        return threads
    }

    /// ISO 8601 like JS `Date.parse`; nil where JS gives NaN (the row is then neither dropped nor snoozed).
    static func parseDate(_ s: String) -> Date? {
        for f in dateFormatters { if let d = f.date(from: s) { return d } }
        return nil
    }

    /// Created once (expensive); ISO8601DateFormatter is thread-safe for parsing.
    nonisolated(unsafe) private static let dateFormatters: [ISO8601DateFormatter] = [
        [.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime], [.withFullDate],
    ].map { (options: ISO8601DateFormatter.Options) in
        let f = ISO8601DateFormatter()
        f.formatOptions = options
        return f
    }
}
