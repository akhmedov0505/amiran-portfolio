import Foundation

enum BuildInfo {
    // Compiled into the executable: unlike a replaced Info.plist this identifies the running code.
    static let version = "0.8.0"
    static let windowTitle = "Барбос 0.8 · Голос и iPhone"
    static let features = ["telegram", "onboarding", "wake-word", "browser", "notes", "action-memory", "phone-companion"]
    static var runningPath: String { Bundle.main.bundleURL.path }
}
struct BrowserLink {
    static func website(_ raw: String) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.contains(where: { $0.isWhitespace }), !value.isEmpty else { return nil }
        let string = value.contains("://") ? value : "https://" + value
        guard let components = URLComponents(string: string), ["https", "http"].contains(components.scheme?.lowercased() ?? ""), let host = components.host, !host.isEmpty, (host.contains(".") || host == "localhost"), components.user == nil, components.password == nil else { return nil }
        return components.url
    }
    static func search(_ query: String) -> URL? {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var components = URLComponents(string: "https://www.google.com/search")!; components.queryItems = [URLQueryItem(name: "q", value: query)]; return components.url
    }
}
