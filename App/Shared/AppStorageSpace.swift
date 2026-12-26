import ArmoryKit
import Foundation

/// Where settings and files are kept. The demo build ("Debug Demo" in project.yml) has its own identifier, so macOS keeps
/// everything it saves apart from the real app: trying things with sample data can't touch the user's settings, library,
/// safety copies or backups.
enum AppStorageSpace {
    private static let demoID = "com.ceadd.ArmoryAtHome.demo"
    static let isDemoBuild = Bundle.main.object(forInfoDictionaryKey: "ArmoryDemoBuild") as? String == "YES"

    /// `-demo` in the real app stops here, before anything is opened: it can't be kept apart from the user's own settings.
    static func refuseDemoInRealApp() {
        guard !isDemoBuild, ProcessInfo.processInfo.arguments.contains("-demo") else { return }
        FileHandle.standardError.write(Data("-demo needs the demo build: use the \"Debug Demo\" configuration.\n".utf8))
        exit(64)
    }

    /// Use this instead of `UserDefaults.standard` (views get it through `defaultAppStorage`).
    nonisolated(unsafe) static let defaults = UserDefaults.standard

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
        precondition(isDemoBuild && Bundle.main.bundleIdentifier == demoID)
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
