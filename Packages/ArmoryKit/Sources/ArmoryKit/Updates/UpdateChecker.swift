import Foundation

public enum UpdateCheckResult: Equatable, Sendable {
    case upToDate
    case available(version: SemanticVersion, notes: String, downloadURL: URL?, pageURL: URL)
}

public enum UpdateError: Error, Equatable {
    case network, badResponse, invalidVersion
}

/// Checks the project's latest GitHub release. The only network call the app makes on its own.
public struct UpdateChecker: Sendable {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/ceadd/armory-at-home/releases/latest")!
    public static let repositoryURL = URL(string: "https://github.com/ceadd/armory-at-home")!

    private let fetch: @Sendable (URL) async throws -> Data

    public init(fetch: @Sendable @escaping (URL) async throws -> Data) {
        self.fetch = fetch
    }

    public static let live = UpdateChecker { url in
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ArmoryAtHome", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw UpdateError.badResponse }
        return data
    }

    public func check(currentVersion: String) async throws -> UpdateCheckResult {
        guard let current = SemanticVersion(currentVersion) else { throw UpdateError.invalidVersion }
        let data: Data
        do {
            data = try await fetch(Self.latestReleaseURL)
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.network
        }
        guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data),
              let latest = SemanticVersion(release.tagName) else { throw UpdateError.badResponse }
        guard latest > current else { return .upToDate }
        let dmg = release.assets.first { $0.name.lowercased().hasSuffix(".dmg") }?.browserDownloadURL
        return .available(version: latest, notes: release.body ?? "", downloadURL: dmg, pageURL: release.htmlURL)
    }

    /// Automatic checks happen at most once a day.
    public static func shouldAutoCheck(enabled: Bool, last: Date?, now: Date) -> Bool {
        guard enabled else { return false }
        guard let last else { return true }
        return now.timeIntervalSince(last) >= 86400
    }
}
