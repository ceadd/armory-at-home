import AppKit
import ArmoryKit
import SwiftData
import UniformTypeIdentifiers

extension UTType {
    static let armoryBackup = UTType(exportedAs: "com.ceadd.armorybackup", conformingTo: .data)
}

enum AppInfo {
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0" }
    static var safetyBackupDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "Armory At Home/Safety Backups")
    }
}

/// File › Back Up… and File › Restore from Backup….
@MainActor enum BackupController {
    static func backUp(context: ModelContext) {
        let panel = NSSavePanel()
        panel.title = "Back Up Armory At Home"
        panel.nameFieldStringValue = AutoBackupPolicy.manualFileName(for: .now)
        panel.allowedContentTypes = [.armoryBackup]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        context.saveOrAlert()
        let container = context.container
        let version = AppInfo.version
        Task {
            do {
                let m = try await Task.detached(priority: .userInitiated) {
                    try BackupExporter.export(container: container, appVersion: version, to: url)
                }.value
                alert("Backup saved", "\(summary(m))\n\nKeep it somewhere safe, like an external drive.", style: .informational)
            } catch {
                alert("Couldn't back up", "\(error.localizedDescription) Any earlier file with that name was left as it was.", style: .warning)
            }
        }
    }

    static func restore(context: ModelContext, state: AppState) {
        let panel = NSOpenPanel()
        panel.title = "Restore from Backup"
        panel.allowedContentTypes = [.armoryBackup]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let m = try BackupService.readManifest(at: url)
            let confirm = NSAlert()
            confirm.messageText = "Restore the backup from \(m.createdAt.formatted(date: .long, time: .shortened))?"
            confirm.informativeText = "\(summary(m))\n\nThis replaces everything in your library. Your current data will be saved first, so you can undo this by restoring that copy."
            confirm.alertStyle = .critical
            confirm.addButton(withTitle: "Restore")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
            // Close anything showing a record that's about to be replaced.
            state.sheet = nil
            state.selectedFirearmID = nil
            state.selectedLotID = nil
            state.selectedTripID = nil
            state.selectedGearID = nil
            state.selection = .overview
            let safety = try BackupService.restore(from: url, into: context, appVersion: AppInfo.version,
                                                   safetyBackupDirectory: AppInfo.safetyBackupDirectory)
            try? AutoBackupPolicy.pruneSafetyBackups(directory: AppInfo.safetyBackupDirectory, keep: 5)
            let done = NSAlert()
            done.messageText = "Library restored"
            done.informativeText = "Your previous data was saved as “\(safety.lastPathComponent)”."
            done.addButton(withTitle: "OK")
            done.addButton(withTitle: "Show Safety Copy")
            if done.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.activateFileViewerSelecting([safety]) }
        } catch let BackupError.newerFormat(found, _) {
            alert("This backup is from a newer version", "It was made by a newer Armory At Home (format \(found)). Update the app, then try again.", style: .warning)
        } catch BackupError.notABackup {
            alert("That file isn't a backup", "Choose a file ending in .armorybackup made by Armory At Home.", style: .warning)
        } catch let BackupError.corrupt(reason) {
            alert("The backup is damaged", "\(reason) Nothing in your library was changed.", style: .warning)
        } catch {
            alert("Couldn't restore", "\(error.localizedDescription) Nothing in your library was changed.", style: .warning)
        }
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
