import AppKit
import ArmoryKit
import Foundation

/// Where the library lives (outside the old sandbox container since 1.0.4).
enum LibraryLocation {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Armory At Home")
    }
    static var storeURL: URL { folder.appending(path: LibraryMigration.storeName) }

    private static let fingerprintKey = "legacyLibraryFingerprint"
    private static let switchKey = "switchToLegacyLibraryOnLaunch"

    /// First launch after leaving the sandbox: copy the library and settings over (originals are kept).
    /// Also performs a switch to the old library that the user asked for on the previous launch.
    static func migrateFromSandboxIfNeeded() {
        let defaults = UserDefaults.standard
        let legacy = LibraryMigration.legacyDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        if defaults.bool(forKey: switchKey) {
            defaults.removeObject(forKey: switchKey)
            if (try? LibraryMigration.replaceWithLegacy(from: legacy, to: folder, asideName: "Set aside \(stamp) (before switching)")) != nil {
                rememberLegacyState()
            }
        }

        let copied = (try? LibraryMigration.copyLegacyLibrary(from: legacy, to: folder)) ?? false
        if copied || defaults.string(forKey: fingerprintKey) == nil { rememberLegacyState() }

        guard !defaults.bool(forKey: "migratedSandboxSettings") else { return }
        let legacyPrefs = URL(fileURLWithPath: NSHomeDirectory())
            .appending(path: "Library/Containers/com.ceadd.ArmoryAtHome/Data/Library/Preferences/com.ceadd.ArmoryAtHome.plist")
        if let old = NSDictionary(contentsOf: legacyPrefs) as? [String: Any] {
            for (key, value) in old where defaults.object(forKey: key) == nil && !key.hasPrefix("NS") {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(true, forKey: "migratedSandboxSettings")
    }

    // MARK: Safeguard: an older version wrote to the old library after the move

    static func rememberLegacyState() {
        if let fp = LibraryMigration.fingerprint(of: LibraryMigration.legacyDirectory) {
            UserDefaults.standard.set(fp, forKey: fingerprintKey)
        }
    }

    static var legacyChangedSinceMove: Bool {
        guard let recorded = UserDefaults.standard.string(forKey: fingerprintKey),
              let now = LibraryMigration.fingerprint(of: LibraryMigration.legacyDirectory) else { return false }
        return recorded != now
    }

    /// The user chose the old library's newer copy: switch on the next launch (before the library opens).
    @MainActor static func switchToLegacyAndRelaunch() {
        UserDefaults.standard.set(true, forKey: switchKey)
        relaunch()
    }

    @MainActor static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }

    private static var stamp: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HHmm"
        return f.string(from: .now)
    }
}
