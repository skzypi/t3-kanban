import Foundation

/// Counters shown next to the menu bar icon, summed over all projects. Snoozed cards are left out.
public struct BoardCounts: Equatable, Sendable {
    public let answer: Int
    public let react: Int

    public init(answer: Int, react: Int) {
        self.answer = answer
        self.react = react
    }
}
