import AppKit
import ArmoryKit
import SwiftData
import UniformTypeIdentifiers

extension UTType {
    static let armoryBackup = UTType(exportedAs: "com.ceadd.armorybackup", conformingTo: .data)
}

enum AppInfo {
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0" }
    static var safetyBackupDirectory: URL { AppStorageSpace.folder.appending(path: "Safety Backups") }
}

/// File › Back Up… and File › Restore from Backup….
@MainActor enum BackupController {
    private static var backupsRunning = 0
    private(set) static var isRestoring = false

    static func backUp(context: ModelContext) {
        let panel = NSSavePanel()
        panel.title = "Back Up Armory At Home"
        panel.nameFieldStringValue = AutoBackupPolicy.manualFileName(for: .now)
        panel.allowedContentTypes = [.armoryBackup]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        ArmoryLog.backup.notice("Manual backup: start")
        context.saveOrAlert()
        let container = context.container
        let version = AppInfo.version
        backupsRunning += 1
        Task {
            do {
                defer { backupsRunning -= 1 }
                let m = try await Task.detached(priority: .userInitiated) {
                    try await BackupExporter.exportInBackground(container: container, appVersion: version, to: url)
                }.value
                ArmoryLog.backup.notice("Manual backup: done (\(m.missingFiles?.count ?? 0, privacy: .public) missing files)")
                if let missing = missingFilesMessage(m) {
                    alert("Backup saved, but it's incomplete", "\(missing) Everything else was saved. Keep any older backups: they may still have it.", style: .warning)
                    return
                }
                alert("Backup saved", "\(summary(m))\n\nKeep it somewhere safe, like an external drive.", style: .informational)
            } catch {
                ArmoryLog.backup.error("Manual backup: failed (\(ArmoryLog.code(error), privacy: .public))")
                alert("Couldn't back up", "\(error.localizedDescription) Any earlier file with that name was left as it was.", style: .warning)
            }
        }
    }

    static func restore(context: ModelContext, state: AppState) {
        guard !isRestoring else { return }
        guard !state.isFormOpen else {
            alert("Finish what's open first", "Save or cancel the open form, then restore. Restoring replaces everything, so anything you've typed would be lost.", style: .informational)
            return
        }
        let panel = NSOpenPanel()
        panel.title = "Restore from Backup"
        panel.allowedContentTypes = [.armoryBackup]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        func release() { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let m = try BackupService.readManifest(at: url)
            let confirm = NSAlert()
            confirm.messageText = "Restore the backup from \(m.createdAt.formatted(date: .long, time: .shortened))?"
            confirm.informativeText = "\(summary(m))\n\nThis replaces everything in your library. Your current data will be saved first, so you can undo this by restoring that copy."
            confirm.alertStyle = .critical
            confirm.addButton(withTitle: "Restore")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { release(); return }
            ArmoryLog.restore.notice("Restore: start (from version \(m.appVersion, privacy: .public))")
            isRestoring = true
            Task {
                let result = await replaceLibrary(from: url, context: context, state: state)
                release()
                report(result)
            }
        } catch {
            release()
            reportFailure(error)
        }
    }

    /// Takes every record off the screen, restores, then shows the library again.
    private static func replaceLibrary(from url: URL, context: ModelContext, state: AppState) async -> Result<URL, any Error> {
        state.sheet = nil
        state.selectedFirearmID = nil
        state.selectedLotID = nil
        state.selectedTripID = nil
        state.selectedGearID = nil
        state.selection = .overview
        state.isRestoring = true
        defer { state.isRestoring = false; isRestoring = false }
        do {
            // Let the windows change first. Closing them can save an edit (a tax rate), which belongs in the safety copy.
            // Then wait for a running backup, which would otherwise mix old and new records.
            repeat { try await Task.sleep(for: .milliseconds(150)) } while backupsRunning > 0 || AutoBackupController.running
            let safety = try await BackupService.restoreInBackground(from: url, into: context, appVersion: AppInfo.version,
                                                                     safetyBackupDirectory: AppInfo.safetyBackupDirectory)
            ArmoryLog.restore.notice("Restore: done")
            try? AutoBackupPolicy.pruneSafetyBackups(directory: AppInfo.safetyBackupDirectory, keep: 5)
            return .success(safety)
        } catch {
            return .failure(error)
        }
    }

    private static func report(_ result: Result<URL, any Error>) {
        switch result {
        case let .success(safety):
            let done = NSAlert()
            done.messageText = "Library restored"
            done.informativeText = "Your previous data was saved as “\(safety.lastPathComponent)”."
            done.addButton(withTitle: "OK")
            done.addButton(withTitle: "Show Safety Copy")
            if done.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.activateFileViewerSelecting([safety]) }
        case let .failure(error):
            reportFailure(error)
        }
    }

    private static func reportFailure(_ error: any Error) {
        do { throw error
        } catch let BackupError.newerFormat(found, _) {
            ArmoryLog.restore.error("Restore: refused, newer format \(found, privacy: .public)")
            alert("This backup is from a newer version", "It was made by a newer Armory At Home (format \(found)). Update the app, then try again.", style: .warning)
        } catch BackupError.notABackup {
            ArmoryLog.restore.error("Restore: refused, not a backup")
            alert("That file isn't a backup", "Choose a file ending in .armorybackup made by Armory At Home.", style: .warning)
        } catch let BackupError.corrupt(reason) {
            ArmoryLog.restore.error("Restore: refused, damaged file")
            alert("The backup is damaged", "\(reason) Nothing in your library was changed.", style: .warning)
        } catch {
            ArmoryLog.restore.error("Restore: failed (\(ArmoryLog.code(error), privacy: .public))")
            alert("Couldn't restore", "\(error.localizedDescription) Nothing in your library was changed.", style: .warning)
        }
    }

    /// Names photos and documents the backup couldn't include, or nil when it's complete.
    static func missingFilesMessage(_ m: BackupManifest) -> String? {
        guard let files = m.missingFiles, !files.isEmpty else { return nil }
        let names = files.prefix(3).map { "“\($0.isEmpty ? "Untitled" : $0)”" }.joined(separator: ", ")
        let more = files.count > 3 ? " and \(files.count - 3) more" : ""
        return "\(files.count) photo\(files.count == 1 ? "" : "s") or document\(files.count == 1 ? "" : "s") couldn't be found on this Mac: \(names)\(more)."
    }

    static func summary(_ m: BackupManifest) -> String {
        let c = m.counts
        func n(_ key: String, _ word: String) -> String {
            let v = c[key, default: 0]
            return "\(v) \(word)\(v == 1 ? "" : "s")"
        }
        return [n("firearms", "firearm"), n("lots", "ammo purchase"), n("trips", "range trip"), n("attachments", "photo or document")]
            .joined(separator: ", ")
            .replacingOccurrences(of: "photo or documents", with: "photos or documents")
    }

    private static func alert(_ title: String, _ text: String, style: NSAlert.Style) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = style
        a.runModal()
    }
}
