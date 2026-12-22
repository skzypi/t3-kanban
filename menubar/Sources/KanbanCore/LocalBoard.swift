import Foundation

public struct LocalBoardError: Error, Equatable, Sendable {
    /// Polish, shown in the popover.
    public let message: String

    public init(message: String) { self.message = message }
}

/// The icon counts, computed in the app from T3's database (the same rules as the Node board).
public enum LocalBoard {
    /// `$T3_USERDATA/statev2.sqlite`, else `~/.t3/userdata/statev2.sqlite` (same as `server.js`).
    public static func defaultDBPath(environment: [String: String] = ProcessInfo.processInfo.environment,
                                     home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        let userdata = environment["T3_USERDATA"].map(URL.init(fileURLWithPath:))
            ?? home.appendingPathComponent(".t3/userdata")
        return userdata.appendingPathComponent("statev2.sqlite").path
    }

    /// Manual moves from the Node server's `overrides.json`. Read only: a missing or broken file
    /// counts as "no moves" and is left as it is (the server keeps a copy when it repairs it).
    public static func loadMoves(from url: URL) -> [String: ManualMove] {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object.compactMapValues { value in
            guard let entry = value as? [String: Any], let column = entry["column"] as? String,
                  let auto = entry["autoColumnAtMove"] as? String else { return nil }
            return ManualMove(column: column, autoColumnAtMove: auto, round: entry["round"] as? String)
        }
    }

    public static func counts(threads: [T3Thread], rules: ColumnRules, moves: [String: ManualMove]) -> BoardCounts {
        var answer = 0, react = 0
        for t in threads where !t.snoozed {
            switch ColumnRules.applyOverride(auto: rules.autoColumn(t.state), move: moves[t.id], round: t.round) {
            case "answer": answer += 1
            case "react": react += 1
            default: break
            }
        }
        return BoardCounts(answer: answer, react: react)
    }

    /// Reads `src/threads.sql` and `src/column-rules.json` from the repo on every call (small files),
    /// so a rule change in the repo applies without rebuilding the app.
    public static func read(repoPath: String, dbPath: String, movesURL: URL, now: Date) -> Result<BoardCounts, LocalBoardError> {
        let src = URL(fileURLWithPath: repoPath).appendingPathComponent("src")
        guard let sql = try? String(contentsOf: src.appendingPathComponent("threads.sql"), encoding: .utf8) else {
            return .failure(LocalBoardError(message: "Brak pliku src/threads.sql w \(repoPath) (dysk niepodłączony?)"))
        }
        let rules: ColumnRules
        do {
            rules = try ColumnRules.load(from: src.appendingPathComponent("column-rules.json"))
        } catch {
            return .failure(LocalBoardError(message: "Nie mogę odczytać src/column-rules.json w \(repoPath): \(error.localizedDescription)"))
        }
        do {
            let threads = try T3Database.readThreads(dbPath: dbPath, sql: sql, now: now)
            return .success(counts(threads: threads, rules: rules, moves: loadMoves(from: movesURL)))
        } catch let T3DatabaseError.open(m), let T3DatabaseError.query(m) {
            return .failure(LocalBoardError(message: "Nie mogę odczytać bazy T3: \(m) (\(dbPath))"))
        } catch {
            return .failure(LocalBoardError(message: "Nie mogę odczytać bazy T3: \(error.localizedDescription)"))
        }
    }
}
