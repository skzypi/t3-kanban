import Foundation

/// A server that answers at all is running (even with 500, e.g. T3's DB locked):
/// starting a second one would only fail with EADDRINUSE. The board page shows
/// non-200 answers itself.
public enum ServerHealth {
    public static func isRunning(statusCode: Int?) -> Bool { statusCode != nil }
}
