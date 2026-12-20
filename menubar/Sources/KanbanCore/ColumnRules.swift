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

    public init(column: String, autoColumnAtMove: String) {
        self.column = column
        self.autoColumnAtMove = autoColumnAtMove
    }
}

/// Swift port of `src/columns.js`. Statuses and phrases come from `src/column-rules.json`,
/// and `test/fixtures/columns-cases.json` keeps both implementations equal.
public struct ColumnRules: Sendable {
    public static let columnIDs = ["todo", "answer", "progress", "react", "done"]

    private struct File: Decodable {
        let activeRunStatuses: [String]
        let finishedRunStatuses: [String]
        let replyPhrasesPl: [String]
        let replyPhrasesEn: [String]
        let tailChars: Int
    }

    let active: Set<String>
    let finished: Set<String>
    let tailChars: Int
    let callToAction: NSRegularExpression
    let callToActionEn: NSRegularExpression
    let trailingNoise: NSRegularExpression

    /// JS `\b` is ASCII-only (ICU's is Unicode): emulate it so "żpotwierdź" matches as in Node.
    private static let notWordBefore = "(?<![A-Za-z0-9_])"
    private static let notWordAfter = "(?![A-Za-z0-9_])"

    public static func load(from url: URL) throws -> ColumnRules {
        try ColumnRules(data: Data(contentsOf: url))
    }

    public init(data: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: data)
        let alt = { (words: [String]) in words.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|") }
        active = Set(f.activeRunStatuses)
        finished = Set(f.finishedRunStatuses)
        tailChars = f.tailChars
        callToAction = try NSRegularExpression(pattern: "\(Self.notWordBefore)(?:\(alt(f.replyPhrasesPl)))|\\?", options: .caseInsensitive)
        callToActionEn = try NSRegularExpression(pattern: "\(Self.notWordBefore)(?:\(alt(f.replyPhrasesEn)))\(Self.notWordAfter)", options: .caseInsensitive)
        trailingNoise = try NSRegularExpression(pattern: "[\\s*_`)\\]\"'”»]+$")
    }

    public func endsWithQuestion(_ text: String) -> Bool {
        let ns = text as NSString
        let trimmed = trailingNoise.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: "")
        return trimmed.hasSuffix("?")
    }

    public func asksForReply(_ text: String?) -> Bool {
        guard let text else { return false }
        let ns = text as NSString
        // Same as JS `text.slice(-400)`: the last 400 UTF-16 units, not 400 characters.
        let tail = ns.length > tailChars ? ns.substring(from: ns.length - tailChars) : text
        let range = NSRange(location: 0, length: (tail as NSString).length)
        return endsWithQuestion(text)
            || callToAction.firstMatch(in: tail, range: range) != nil
            || callToActionEn.firstMatch(in: tail, range: range) != nil
    }

    public func autoColumn(_ t: ThreadState) -> String {
        if t.settled { return "done" }
        if t.pendingRequest { return "answer" }
        if let s = t.runStatus, active.contains(s) { return "progress" }
        if let s = t.runStatus, finished.contains(s) { return asksForReply(t.lastAssistantText) ? "answer" : "react" }
        return "todo"
    }

    /// A move applies only while the automatic column is still the one it was made against.
    public static func applyOverride(auto: String, move: ManualMove?) -> String {
        guard let move, move.autoColumnAtMove == auto, columnIDs.contains(move.column) else { return auto }
        return move.column
    }
}
