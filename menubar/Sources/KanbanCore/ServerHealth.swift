import Foundation

/// A server that answers at all is running (even with 500, e.g. T3's DB locked):
/// starting a second one would only fail with EADDRINUSE. Non-200 answers are a
/// board problem to show to the user instead.
public enum ServerHealth {
    public static func isRunning(statusCode: Int?) -> Bool { statusCode != nil }

    public static func problem(statusCode: Int, body: Data) -> String? {
        guard statusCode != 200 else { return nil }
        struct Payload: Decodable { let error: String }
        let detail = (try? JSONDecoder().decode(Payload.self, from: body))?.error ?? "HTTP \(statusCode)"
        return "Tablica zwraca błąd: \(detail)"
    }
}
