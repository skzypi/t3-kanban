import Foundation

/// The parts of a T3 thread that decide its column.
public struct ThreadState: Equatable, Sendable {
    public var settled: Bool
    public var pendingRequest: Bool
    public var runStatus: String?
    public var lastAssistantText: String?

    public init(settled: Bool, pendingRequest: Bool, runStatus: String?, lastAssistantText: String?) {
        self.settled = settled
        self.pendingRequest = pendingRequest
        self.runStatus = runStatus
        self.lastAssistantText = lastAssistantText
    }
}

/// A manual card move from `overrides.json` (written by the Node server only).
public struct ManualMove: Codable, Equatable, Sendable {
    public let column: String
    public let autoColumnAtMove: String
    /// Round of the session at the move; nil in moves saved by older versions.
    public let round: String?

    public init(column: String, autoColumnAtMove: String, round: String? = nil) {
        self.column = column
        self.autoColumnAtMove = autoColumnAtMove
        self.round = round
    }
}

/// Swift port of `src/columns.js`. Statuses and phrases come from `src/column-rules.json`,
/// and `test/fixtures/columns-cases.json` keeps both implementations equal.
public struct ColumnRules: Sendable {
    public static let columnIDs = ["todo", "answer", "progress", "react", "done"]

    private struct File: Decodable {
        let activeRunStatuses: [String]
        let finishedRunStatuses: [String]
        let askWords: [String]
        let askClauseStart: [String]
        let askPatterns: [String]
        let tailChars: Int
    }

    let active: Set<String>
    let finished: Set<String>
    let tailChars: Int
    let asks: [NSRegularExpression]
    let notProse: [(NSRegularExpression, String)]

    // The same expressions as in `src/columns.js`.
    private static let notWordBefore = #"(?<![\p{L}\p{N}_])"#
    private static let notWordAfter = #"(?![\p{L}\p{N}_])"#
    private static let clauseStart = #"(?:^[\s>*_#\-\d.)`"„“]*|[.!?:;,…–—)][\s*_`"„“]+|(?<![\p{L}\p{N}_])(?:please|then) [*_`]*)"#

    public static func load(from url: URL) throws -> ColumnRules {
        try ColumnRules(data: Data(contentsOf: url))
    }

    public init(data: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: data)
        let alt = { (words: [String]) in words.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") }
        active = Set(f.activeRunStatuses)
        finished = Set(f.finishedRunStatuses)
        tailChars = f.tailChars
        let sources = ["\(Self.notWordBefore)(?:\(alt(f.askWords)))\(Self.notWordAfter)",
                       "\(Self.clauseStart)(?:\(alt(f.askClauseStart)))\(Self.notWordAfter)"] + f.askPatterns
        asks = try sources.map { try NSRegularExpression(pattern: $0, options: [.caseInsensitive, .anchorsMatchLines]) }
        notProse = try [("```[\\s\\S]*?```", ""), (#"\]\([^)\n]{0,2000}\)"#, "]"), (#"https?://\S*[^\s?.,;:!)]"#, "")]
            .map { (try NSRegularExpression(pattern: $0.0), $0.1) }
    }

    public func asksForReply(_ text: String?) -> Bool {
        guard let text else { return false }
        let full = { (s: String) in NSRange(location: 0, length: (s as NSString).length) }
        let prose = notProse.reduce(text) { $1.0.stringByReplacingMatches(in: $0, range: full($0), withTemplate: $1.1) }
        // Same as JS `prose.slice(-400)`: the last 400 UTF-16 units, not 400 characters.
        let ns = prose as NSString
        let tail = ns.length > tailChars ? ns.substring(from: ns.length - tailChars) : prose
        return asks.contains { $0.firstMatch(in: tail, range: full(tail)) != nil }
    }

    public func autoColumn(_ t: ThreadState) -> String {
        if t.settled { return "done" }
        if t.pendingRequest { return "answer" }
        if let s = t.runStatus, active.contains(s) { return "progress" }
        if let s = t.runStatus, finished.contains(s) { return asksForReply(t.lastAssistantText) ? "answer" : "react" }
        return "todo"
    }

    /// A move lasts for one round: until the automatic column changes, or a new run or request starts.
    public static func applyOverride(auto: String, move: ManualMove?, round: String?) -> String {
        guard let move, move.autoColumnAtMove == auto, move.round == nil || move.round == round,
              columnIDs.contains(move.column) else { return auto }
        return move.column
    }
}
