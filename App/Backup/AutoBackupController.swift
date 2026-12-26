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
        let d = AppStorageSpace.defaults
        guard d.bool(forKey: SettingsKeys.autoBackupEnabled) else { return }
        let freq = BackupFrequency(rawValue: d.string(forKey: SettingsKeys.autoBackupFrequency) ?? "") ?? .weekly
        let lastTime = d.double(forKey: SettingsKeys.lastAutoBackup)
        let last = lastTime > 0 ? Date(timeIntervalSince1970: lastTime) : nil
        guard AutoBackupPolicy.isDue(last: last, frequency: freq, now: .now), !Self.running, !BackupController.isRestoring else { return }
        Task { await runNow() }
    }

    /// Shared, so Settings › Back Up Now and the hourly check never write at the same time.
    private(set) static var running = false

    /// Backs up into the chosen folder now (off the main thread). Returns an error message, or nil on success.
    @discardableResult
    func runNow() async -> String? {
        guard !Self.running else { return "A backup is already running." }
        guard !BackupController.isRestoring else { return "A restore is running. Try again when it's done." }
        Self.running = true
        defer { Self.running = false }
        let d = AppStorageSpace.defaults
        guard let folder = Self.resolveFolder() else {
            let msg = "Choose a backup folder in Settings › Backups."
            d.set(msg, forKey: Self.lastErrorKey)
            return msg
        }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        ArmoryLog.backup.notice("Automatic backup: start")
        try? container.mainContext.save()
        let container = self.container
        let version = AppInfo.version
        let keep = d.object(forKey: SettingsKeys.autoBackupKeep) as? Int ?? 10
        do {
            let file = folder.appending(path: AutoBackupPolicy.fileName(for: .now))
            let manifest = try await Task.detached(priority: .utility) {
                let manifest = try await BackupExporter.exportInBackground(container: container, appVersion: version, to: file)
                // Prune only after the new backup was written and verified, and only when it's complete:
                // an older backup may hold the only copy of a missing photo.
                if manifest.missingFiles == nil { try AutoBackupPolicy.prune(directory: folder, keep: max(keep, 1)) }
                return manifest
            }.value
            ArmoryLog.backup.notice("Automatic backup: done (\(manifest.missingFiles?.count ?? 0, privacy: .public) missing files)")
            d.set(Date.now.timeIntervalSince1970, forKey: SettingsKeys.lastAutoBackup)
            if let missing = BackupController.missingFilesMessage(manifest) {
                let msg = "\(missing) Older backups are being kept in case they have it."
                d.set(msg, forKey: Self.lastErrorKey)
                return msg
            }
            d.removeObject(forKey: Self.lastErrorKey)
            return nil
        } catch {
            ArmoryLog.backup.error("Automatic backup: failed (\(ArmoryLog.code(error), privacy: .public))")
            let msg = "The last automatic backup failed: \(error.localizedDescription)"
            d.set(msg, forKey: Self.lastErrorKey)
            return msg
        }
    }

    static func resolveFolder() -> URL? {
        guard let data = AppStorageSpace.defaults.data(forKey: SettingsKeys.autoBackupBookmark) else { return nil }
        var stale = false
        // Bookmarks saved by the sandboxed versions may only resolve without the security scope.
        guard let url = (try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale))
                ?? (try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)) else { return nil }
        if stale {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                AppStorageSpace.defaults.set(fresh, forKey: SettingsKeys.autoBackupBookmark)
            }
        }
        return url
    }

    static func saveFolder(_ url: URL) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        AppStorageSpace.defaults.set(data, forKey: SettingsKeys.autoBackupBookmark)
    }
}
