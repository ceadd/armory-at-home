import Foundation

public enum WebLink {
    /// A web address as people type it ("example.com/item"), or nil when it isn't one. Adds https:// when it's missing.
    public static func url(from text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        guard let url = URL(string: t.contains("://") ? t : "https://" + t),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, host.contains(".") else { return nil }
        return url
    }
}
