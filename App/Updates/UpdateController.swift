import AppKit
import ArmoryKit
import Observation

struct UpdateInfo: Identifiable {
    let version: String
    let notes: String
    let downloadURL: URL?
    let pageURL: URL
    var id: String { version }
}

/// Checks GitHub for a newer release (daily at launch if allowed, or from the menu).
@MainActor @Observable final class UpdateController {
    var available: UpdateInfo?
    private let checker: UpdateChecker

    init(checker: UpdateChecker = .live) {
        self.checker = checker
    }

    func checkOnLaunch() {
        #if DEBUG
        // Debug builds only: `-testUpdateDMG /path/to.dmg -testUpdateVersion 1.2.3` shows the update sheet for a local DMG.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-testUpdateDMG"), i + 1 < args.count {
            let version = args.firstIndex(of: "-testUpdateVersion").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? "99.0.0"
            available = UpdateInfo(version: version, notes: "Local test update.", downloadURL: URL(fileURLWithPath: args[i + 1]),
                                   pageURL: UpdateChecker.repositoryURL)
            return
        }
        #endif
        let d = AppStorageSpace.defaults
        let enabled = d.object(forKey: SettingsKeys.autoCheckUpdates) as? Bool ?? true
        let lastTime = d.double(forKey: SettingsKeys.lastUpdateCheck)
        guard UpdateChecker.shouldAutoCheck(enabled: enabled, last: lastTime > 0 ? Date(timeIntervalSince1970: lastTime) : nil, now: .now) else { return }
        Task { await check(userInitiated: false) }
    }

    func check(userInitiated: Bool) async {
        ArmoryLog.updates.notice("Checking for updates: start (asked by user: \(userInitiated, privacy: .public))")
        do {
            let result = try await checker.check(currentVersion: AppInfo.version)
            AppStorageSpace.defaults.set(Date.now.timeIntervalSince1970, forKey: SettingsKeys.lastUpdateCheck)
            switch result {
            case .upToDate:
                ArmoryLog.updates.notice("Checking for updates: up to date")
                if userInitiated { alert("You're up to date", "Armory At Home \(AppInfo.version) is the newest version.") }
            case let .available(version, notes, download, page):
                ArmoryLog.updates.notice("Checking for updates: \(version.description, privacy: .public) is available")
                available = UpdateInfo(version: version.description, notes: notes, downloadURL: download, pageURL: page)
            }
        } catch UpdateError.network {
            ArmoryLog.updates.error("Checking for updates: no connection")
            if userInitiated {
                alert("Couldn't check for updates", "GitHub couldn't be reached. Check your internet connection and try again.")
            }
        } catch {
            ArmoryLog.updates.error("Checking for updates: failed (\(ArmoryLog.code(error), privacy: .public))")
            if userInitiated {
                alert("Couldn't check for updates", "No published release was found on GitHub. Try again later.")
            }
        }
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
