import Foundation

/// Counters shown next to the menu bar icon, summed over all projects of `/api/board`.
/// The server already leaves snoozed cards out of `projects[].counts`.
public struct BoardCounts: Equatable, Sendable {
    public let answer: Int
    public let react: Int

    public init(answer: Int, react: Int) {
        self.answer = answer
        self.react = react
    }

    private struct Payload: Decodable {
        struct Project: Decodable { let counts: Counts }
        struct Counts: Decodable { let answer: Int; let react: Int }
        let projects: [Project]
    }

    /// Throws for invalid JSON and for error payloads such as `{"error": "..."}`.
    public static func parse(_ data: Data) throws -> BoardCounts {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        return payload.projects.reduce(BoardCounts(answer: 0, react: 0)) {
            BoardCounts(answer: $0.answer + $1.counts.answer, react: $0.react + $1.counts.react)
        }
    }
}
