import AppKit
import SwiftUI

/// Shown instead of the library when it can't be opened (instead of crashing).
struct LibraryErrorView: View {
    let message: String
    @State private var movedAside = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 44)).foregroundStyle(.orange)
            Text("Armory At Home couldn't open your library").font(.title2.weight(.semibold))
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520).textSelection(.enabled)
            if movedAside {
                Text("Your old library was kept next to the new one. Quit and reopen Armory At Home, then use File › Restore from Backup… if you have a backup.")
                    .multilineTextAlignment(.center).frame(maxWidth: 520)
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.borderedProminent)
            } else {
                HStack {
                    Button("Show Library in Finder") { NSWorkspace.shared.activateFileViewerSelecting([LibraryLocation.storeURL]) }
                    Button("Start a New Library…") { startOver() }
                    Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func startOver() {
        let alert = NSAlert()
        alert.messageText = "Start a new, empty library?"
        alert.informativeText = "Your current library files are renamed and kept, not deleted. You can restore a backup into the new library."
        alert.addButton(withTitle: "Start New Library")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try LibraryLocation.startNewLibrary()
            movedAside = true
        } catch {
            let failed = NSAlert()
            failed.messageText = "Couldn't start a new library"
            failed.informativeText = "\(error.localizedDescription) Nothing was changed."
            failed.runModal()
        }
    }
}
