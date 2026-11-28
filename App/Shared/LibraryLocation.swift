import ArmoryKit
import Foundation

/// Where the library lives (outside the old sandbox container since 1.0.4).
enum LibraryLocation {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Armory At Home")
    }
    static var storeURL: URL { folder.appending(path: LibraryMigration.storeName) }

    /// First launch after leaving the sandbox: copy the library and settings over (originals are kept).
    static func migrateFromSandboxIfNeeded() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? LibraryMigration.copyLegacyLibrary(from: LibraryMigration.legacyDirectory, to: folder)

        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "migratedSandboxSettings") else { return }
        let legacyPrefs = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Containers/com.ceadd.ArmoryAtHome/Data/Library/Preferences/com.ceadd.ArmoryAtHome.plist")
        if let old = NSDictionary(contentsOf: legacyPrefs) as? [String: Any] {
            for (key, value) in old where defaults.object(forKey: key) == nil && !key.hasPrefix("NS") {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(true, forKey: "migratedSandboxSettings")
    }
}
