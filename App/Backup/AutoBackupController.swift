import ArmoryKit
import Foundation
import SwiftData

/// Runs automatic backups while the app is open (checks at launch and hourly).
@MainActor final class AutoBackupController {
    static let lastErrorKey = "autoBackupLastError"
    private let container: ModelContainer
    private var timer: Timer?

    init(container: ModelContainer) {
        self.container = container
    }

    func start() {
        runIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.runIfDue() }
        }
    }

    func runIfDue() {
        let d = UserDefaults.standard
        guard d.bool(forKey: SettingsKeys.autoBackupEnabled) else { return }
        let freq = BackupFrequency(rawValue: d.string(forKey: SettingsKeys.autoBackupFrequency) ?? "") ?? .weekly
        let lastTime = d.double(forKey: SettingsKeys.lastAutoBackup)
        let last = lastTime > 0 ? Date(timeIntervalSince1970: lastTime) : nil
        guard AutoBackupPolicy.isDue(last: last, frequency: freq, now: .now) else { return }
        _ = runNow()
    }

    /// Backs up into the chosen folder now. Returns an error message, or nil on success.
    @discardableResult
    func runNow() -> String? {
        let d = UserDefaults.standard
        guard let folder = Self.resolveFolder() else {
            let msg = "Choose a backup folder in Settings › Backups."
            d.set(msg, forKey: Self.lastErrorKey)
            return msg
        }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        do {
            let file = folder.appending(path: AutoBackupPolicy.fileName(for: .now))
            try BackupService.export(from: container.mainContext, appVersion: AppInfo.version, to: file)
            let keep = d.object(forKey: SettingsKeys.autoBackupKeep) as? Int ?? 10
            try AutoBackupPolicy.prune(directory: folder, keep: max(keep, 1))
            d.set(Date.now.timeIntervalSince1970, forKey: SettingsKeys.lastAutoBackup)
            d.removeObject(forKey: Self.lastErrorKey)
            return nil
        } catch {
            let msg = "The last automatic backup failed: \(error.localizedDescription)"
            d.set(msg, forKey: Self.lastErrorKey)
            return msg
        }
    }

    static func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: SettingsKeys.autoBackupBookmark) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: SettingsKeys.autoBackupBookmark)
        }
        return url
    }

    static func saveFolder(_ url: URL) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: SettingsKeys.autoBackupBookmark)
    }
}
