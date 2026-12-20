import Foundation

/// What the menu bar icon shows.
public enum IconState: Equatable, Sendable {
    case idle
    case counts(answer: Int, react: Int)
    case offline

    public static func from(_ result: Result<BoardCounts, Error>) -> IconState {
        switch result {
        case .failure: return .offline
        case .success(let c) where c.answer == 0 && c.react == 0: return .idle
        case .success(let c): return .counts(answer: c.answer, react: c.react)
        }
    }
}

/// What appears next to the icon glyph for a given state and `IconStyle`.
public enum IconBadge: Equatable, Sendable {
    case none
    /// nil = that counter is not shown.
    case counters(answer: Int?, react: Int?)
    /// A dot: red when something waits for an answer, yellow when only reactions wait.
    case dot(answer: Bool)

    public static func of(_ state: IconState, style: IconStyle) -> IconBadge {
        guard case let .counts(answer, react) = state else { return .none }
        switch style {
        case .both:
            return .counters(answer: answer > 0 ? answer : nil, react: react > 0 ? react : nil)
        case .answerOnly:
            return answer > 0 ? .counters(answer: answer, react: nil) : .none
        case .dot:
            return .dot(answer: answer > 0)
        }
    }
}
