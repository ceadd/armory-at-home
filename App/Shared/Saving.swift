import AppKit
import ArmoryKit
import SwiftData

extension ModelContext {
    /// Saves, and tells the user if it fails instead of silently losing the change.
    @MainActor func saveOrAlert(file: String = #fileID, line: Int = #line) {
        ArmoryLog.library.notice("Saving (\(file, privacy: .public):\(line, privacy: .public)): start")
        do {
            try save()
            ArmoryLog.library.notice("Saving: done")
        } catch {
            ArmoryLog.library.error("Saving: failed (\(ArmoryLog.code(error), privacy: .public))")
            let alert = NSAlert()
            alert.messageText = "Couldn't save your change"
            alert.informativeText = "\(error.localizedDescription)\n\nYour library hasn't been damaged. Try again, and if it keeps happening, back up (File › Back Up…) and restart the app."
            alert.alertStyle = .warning
            alert.runModal()
        }
    }
}

/// Logs every save of the library, including the automatic ones SwiftData makes by itself.
@MainActor enum LibraryWatcher {
    private static var token: (any NSObjectProtocol)?

    static func start() {
        token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: nil) { note in
            func count(_ key: ModelContext.NotificationKey) -> Int {
                (note.userInfo?[key.rawValue] as? [PersistentIdentifier])?.count ?? (note.userInfo?[key.rawValue] as? Set<PersistentIdentifier>)?.count ?? 0
            }
            ArmoryLog.library.notice("Library saved: \(count(.insertedIdentifiers), privacy: .public) added, \(count(.updatedIdentifiers), privacy: .public) changed, \(count(.deletedIdentifiers), privacy: .public) deleted")
        }
    }
}
