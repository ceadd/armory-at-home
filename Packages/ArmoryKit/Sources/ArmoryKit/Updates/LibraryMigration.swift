import Foundation

/// Copies the library out of the old App Sandbox container (versions up to 1.0.3).
public enum LibraryMigration {
    public static let storeName = "ArmoryAtHome.store"

    /// The folder versions up to 1.0.3 kept their library in.
    public static var legacyDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Containers/com.ceadd.ArmoryAtHome/Data/Library/Application Support")
    }

    /// Copies the library (store files, external photo data, safety backups) when `destination` has none yet.
    /// The original files are left where they are. Returns true when something was copied.
    /// If any copy fails, partial copies are removed and the error is thrown, so the next launch tries again.
    @discardableResult
    public static func copyLegacyLibrary(from legacy: URL, to destination: URL) throws -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacy.appending(path: storeName).path),
              !fm.fileExists(atPath: destination.appending(path: storeName).path) else { return false }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        var copies: [(URL, URL)] = []
        for name in try fm.contentsOfDirectory(atPath: legacy.path)
        where name.hasPrefix(storeName) || name == ".ArmoryAtHome_SUPPORT" {
            copies.append((legacy.appending(path: name), destination.appending(path: name)))
        }
        let legacyAppFolder = legacy.appending(path: "Armory At Home")
        if let inner = try? fm.contentsOfDirectory(atPath: legacyAppFolder.path) {
            for name in inner where !fm.fileExists(atPath: destination.appending(path: name).path) {
                copies.append((legacyAppFolder.appending(path: name), destination.appending(path: name)))
            }
        }

        var done: [URL] = []
        do {
            // The store goes last, so a half-finished copy never looks like a complete library.
            let ordered = copies.filter { $0.0.lastPathComponent != storeName } + copies.filter { $0.0.lastPathComponent == storeName }
            for (from, to) in ordered {
                try fm.copyItem(at: from, to: to)
                done.append(to)
            }
        } catch {
            for url in done { try? fm.removeItem(at: url) }
            throw error
        }
        return true
    }
}
