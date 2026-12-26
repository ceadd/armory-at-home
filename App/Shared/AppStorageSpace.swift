import ArmoryKit
import Foundation

/// Where settings and files are kept. With `-demo` both are separate from the real ones,
/// so trying things with sample data can't touch the user's settings, library, safety copies or backups.
enum AppStorageSpace {
    private static let demoID = "com.ceadd.ArmoryAtHome.demo"

    /// The build the UI tests use has the demo's identifier built in, so it's always a demo and never sees the real settings.
    static let isDemoBuild = Bundle.main.object(forInfoDictionaryKey: "ArmoryDemoBuild") as? String == "YES"

    /// Call before anything else in the app. macOS also saves settings for an app (window positions, the file panels' last folder),
    /// filed under the app's identifier, so a demo runs under its own.
    static func separateDemo() {
        guard LaunchOptions.current.demo, !isDemoBuild, let info = CFBundleGetInfoDictionary(CFBundleGetMainBundle()),
              info as NSDictionary is NSMutableDictionary else { return }
        (info as NSDictionary as? NSMutableDictionary)?["CFBundleIdentifier"] = demoID
    }

    /// Use this instead of `UserDefaults.standard` (views get it through `defaultAppStorage`).
    nonisolated(unsafe) static let defaults: UserDefaults =
        LaunchOptions.current.demo && Bundle.main.bundleIdentifier != demoID ? UserDefaults(suiteName: demoID)! : .standard

    /// The library, its photos and the safety copies.
    static let folder: URL = LaunchOptions.current.demo ? demoFolder
        : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Armory At Home")

    private static let demoPrefix = "ArmoryAtHome-Demo-"
    private static let demoFolder: URL = {
        #if DEBUG
        if let path = DebugHooks.value("-demoFolder") { return URL(fileURLWithPath: path) }
        #endif
        return FileManager.default.temporaryDirectory.appending(path: "\(demoPrefix)\(ProcessInfo.processInfo.processIdentifier)")
    }()

    /// Every demo starts fresh: default settings and an empty folder. Folders of demos that have quit are removed.
    static func prepareDemo() throws {
        precondition(LaunchOptions.current.demo)
        defaults.removePersistentDomain(forName: demoID)
        let fm = FileManager.default
        let temp = fm.temporaryDirectory
        for name in (try? fm.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix(demoPrefix) {
            guard let pid = pid_t(name.dropFirst(demoPrefix.count)), kill(pid, 0) != 0, errno == ESRCH else { continue }
            try? fm.removeItem(at: temp.appending(path: name))
        }
        // Never load sample data into a folder that already holds a library.
        guard !fm.fileExists(atPath: folder.appending(path: "ArmoryAtHome.store").path) else { throw CocoaError(.fileWriteFileExists) }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }
}
