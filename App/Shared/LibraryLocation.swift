import AppKit
import ArmoryKit
import Foundation

/// Where the library lives (outside the old sandbox container since 1.0.4).
enum LibraryLocation {
    static var folder: URL { AppStorageSpace.folder }
    static var storeURL: URL { folder.appending(path: LibraryMigration.storeName) }

    private static let fingerprintKey = "legacyLibraryFingerprint"
    private static let switchKey = "switchToLegacyLibraryOnLaunch"
    private static let startedNewKey = "startedNewLibrary"

    /// Why switching to the old library didn't work on this launch (the current library was kept).
    @MainActor private(set) static var switchFailure: String?

    /// Sets an unopenable library aside so the next launch starts an empty one.
    static func startNewLibrary() throws {
        ArmoryLog.library.notice("Starting a new library: setting the old one aside")
        try LibraryMigration.moveAside(in: folder, stamp: stamp)
        AppStorageSpace.defaults.set(true, forKey: startedNewKey)
    }

    /// First launch after leaving the sandbox: copy the library and settings over (originals are kept).
    /// Also performs a switch to the old library that the user asked for on the previous launch.
    @MainActor static func migrateFromSandboxIfNeeded() {
        let defaults = AppStorageSpace.defaults
        let legacy = LibraryMigration.legacyDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        if defaults.bool(forKey: switchKey) {
            defaults.removeObject(forKey: switchKey)
            ArmoryLog.library.notice("Switching to the old library: start")
            do {
                try LibraryMigration.replaceWithLegacy(from: legacy, to: folder, asideName: "Set aside \(stamp) (before switching)")
                rememberLegacyState()
                ArmoryLog.library.notice("Switching to the old library: done")
            } catch {
                ArmoryLog.library.error("Switching to the old library: failed (\(ArmoryLog.code(error), privacy: .public)); kept the current one")
                switchFailure = error.localizedDescription
            }
        }

        // After "Start a New Library" the folder is empty on purpose: don't bring the old library back.
        let copied = defaults.bool(forKey: startedNewKey) ? false : (try? LibraryMigration.copyLegacyLibrary(from: legacy, to: folder)) ?? false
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
            AppStorageSpace.defaults.set(fp, forKey: fingerprintKey)
        }
    }

    static var legacyChangedSinceMove: Bool {
        guard let recorded = AppStorageSpace.defaults.string(forKey: fingerprintKey),
              let now = LibraryMigration.fingerprint(of: LibraryMigration.legacyDirectory) else { return false }
        return recorded != now
    }

    /// The user chose the old library's newer copy: switch on the next launch (before the library opens).
    @MainActor static func switchToLegacyAndRelaunch() {
        AppStorageSpace.defaults.set(true, forKey: switchKey)
        relaunch()
    }

    /// Quits and opens again. The reopen runs through launchd: a process the app starts itself is stopped when the app quits.
    @MainActor static func relaunch() {
        ArmoryLog.library.notice("Relaunching")
        let label = "com.ceadd.ArmoryAtHome.relaunch.\(UUID().uuidString.prefix(8))"
        let script = FileManager.default.temporaryDirectory.appending(path: "ArmoryRelaunch-\(label).sh")
        let text = UpdateInstaller.relaunchScript(target: Bundle.main.bundleURL, pid: ProcessInfo.processInfo.processIdentifier, jobLabel: label)
        if (try? text.write(to: script, atomically: true, encoding: .utf8)) != nil {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            p.arguments = ["submit", "-l", label, "--", "/bin/sh", script.path]
            try? p.run()
            p.waitUntilExit()
        }
        NSApp.terminate(nil)
    }

    private static var stamp: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HHmm"
        return f.string(from: .now)
    }
}
