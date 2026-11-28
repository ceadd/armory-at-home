import AppKit
import SwiftData

extension ModelContext {
    /// Saves, and tells the user if it fails instead of silently losing the change.
    @MainActor func saveOrAlert() {
        do {
            try save()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't save your change"
            alert.informativeText = "\(error.localizedDescription)\n\nYour library hasn't been damaged. Try again, and if it keeps happening, back up (File › Back Up…) and restart the app."
            alert.alertStyle = .warning
            alert.runModal()
        }
    }
}
