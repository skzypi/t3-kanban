import Foundation

public enum UpdateCheckError: Error, Equatable, Sendable {
    /// The bytes are not a property list with a dictionary root.
    case badPlist
    /// `CFBundleVersion` is missing or not a positive integer.
    case badBuild
}

/// The version a bundle `Info.plist` declares.
public struct ReleaseInfo: Equatable, Sendable {
    public let short: String
    public let build: Int

    public init(short: String, build: Int) {
        self.short = short
        self.build = build
    }

    public static func parse(plist data: Data) throws -> ReleaseInfo {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any] else { throw UpdateCheckError.badPlist }
        guard let raw = dict["CFBundleVersion"] as? String,
              let build = Int(raw.trimmingCharacters(in: .whitespaces)), build > 0 else { throw UpdateCheckError.badBuild }
        let short = (dict["CFBundleShortVersionString"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "\(build)"
        return ReleaseInfo(short: short, build: build)
    }
}

/// The only outgoing request of the update check: anonymous, uncached, no cookies, nothing about the user.
public enum UpdateRequest {
    public static let url = URL(string: "https://raw.githubusercontent.com/skzypi/t3-kanban/main/menubar/Resources/Info.plist")!

    public static func make() -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.allHTTPHeaderFields = ["User-Agent": "T3Kanban"]
        return request
    }
}
