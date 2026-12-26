import AppKit
import ArmoryKit
import Foundation
import SwiftData

/// Downloads an update, checks it, and installs it over the running app, then relaunches.
@MainActor enum AppUpdater {
    enum Failure: LocalizedError {
        case download, mount, notFound, verify(String), cantReplace(URL), launch
        var errorDescription: String? {
            switch self {
            case .download: "The update didn't download. Check your connection and try again."
            case .mount: "The downloaded disk image couldn't be opened."
            case .notFound: "The disk image didn't contain Armory At Home."
            case let .verify(why): "The downloaded app didn't pass its checks (\(why)). Nothing was changed."
            case .cantReplace: "Armory At Home can't replace itself where it is now. Move it to your Applications folder first."
            case .launch: "The installer couldn't be started. Nothing was changed."
            }
        }
    }

    /// Downloads, checks and stages the update, and starts the installer (which waits for the app to quit).
    /// Call `quitForUpdate()` afterwards.
    static func prepare(_ info: UpdateInfo, progress: @escaping (String) -> Void) async throws {
        guard let dmgURL = info.downloadURL, isAllowedSource(dmgURL) else { throw Failure.download }
        let target = Bundle.main.bundleURL
        guard UpdateInstaller.canReplace(bundleAt: target) else { throw Failure.cantReplace(target) }

        let work = FileManager.default.temporaryDirectory.appending(path: "ArmoryUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

        progress("Downloading \(info.version)…")
        ArmoryLog.updates.notice("Update \(info.version, privacy: .public): downloading")
        let dmg = work.appending(path: "update.dmg")
        do {
            if dmgURL.isFileURL {
                try FileManager.default.copyItem(at: dmgURL, to: dmg)   // debug-only local test
            } else {
                let (temp, response) = try await URLSession.shared.download(from: dmgURL)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.download }
                try FileManager.default.moveItem(at: temp, to: dmg)
            }
        } catch { throw Failure.download }

        progress("Preparing…")
        ArmoryLog.updates.notice("Update: opening the disk image")
        let mount = work.appending(path: "mount")
        let stage = work.appending(path: "stage")
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
        guard await run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, dmg.path]) == 0 else {
            throw Failure.mount
        }
        let found = (try? FileManager.default.contentsOfDirectory(atPath: mount.path))?.first { $0.hasSuffix(".app") }
        let staged = stage.appending(path: target.lastPathComponent)
        var copied = false
        if let found {
            copied = await run("/usr/bin/ditto", [mount.appending(path: found).path, staged.path]) == 0
        }
        _ = await run("/usr/bin/hdiutil", ["detach", mount.path, "-quiet", "-force"])
        guard copied else { throw Failure.notFound }

        progress("Checking the new version…")
        ArmoryLog.updates.notice("Update: checking the new version")
        do {
            try UpdateInstaller.checkBundle(staged, expectedID: Bundle.main.bundleIdentifier ?? "com.ceadd.ArmoryAtHome",
                                            newerThan: SemanticVersion(AppInfo.version) ?? SemanticVersion("0.0.0")!)
        } catch UpdateInstaller.InstallError.wrongApp {
            throw Failure.verify("it isn't Armory At Home")
        } catch UpdateInstaller.InstallError.notNewer {
            throw Failure.verify("it isn't newer than this version")
        } catch {
            throw Failure.verify("it couldn't be read")
        }
        guard await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.path]) == 0 else {
            throw Failure.verify("its code signature is broken")
        }
        _ = await run("/usr/bin/xattr", ["-cr", staged.path])

        progress("Installing and relaunching…")
        ArmoryLog.updates.notice("Update: starting the installer")
        let label = "com.ceadd.ArmoryAtHome.updater.\(UUID().uuidString.prefix(8))"
        let script = work.appending(path: "install.sh")
        try UpdateInstaller.installScript(newApp: staged, target: target, pid: ProcessInfo.processInfo.processIdentifier, jobLabel: label)
            .write(to: script, atomically: true, encoding: .utf8)
        // Run through launchd: a process the app starts itself is killed when the app quits.
        guard await run("/bin/launchctl", ["submit", "-l", label, "--", "/bin/sh", script.path]) == 0 else {
            throw Failure.launch
        }
    }

    /// Quits so the installer can replace the app. Closes windows first (an open sheet can stop a normal quit),
    /// and exits directly if macOS doesn't let the app quit within a few seconds.
    static func quitForUpdate(container: ModelContainer?) {
        ArmoryLog.updates.notice("Update: quitting so the installer can replace the app")
        try? container?.mainContext.save()
        for window in NSApp.windows { window.sheets.forEach { window.endSheet($0) } }
        NSApp.terminate(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            ArmoryLog.updates.error("Update: the app didn't quit in time; exiting directly")
            try? container?.mainContext.save()
            exit(0)
        }
    }

    private static func isAllowedSource(_ url: URL) -> Bool {
        #if DEBUG
        if url.isFileURL { return true }
        #endif
        return UpdateInstaller.isTrustedDownload(url)
    }

    /// Runs a tool and returns its exit status (off the main thread).
    private static func run(_ tool: String, _ args: [String]) async -> Int32 {
        await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return -1 }
            p.waitUntilExit()
            return p.terminationStatus
        }.value
    }
}
