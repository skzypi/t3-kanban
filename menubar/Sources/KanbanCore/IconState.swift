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
