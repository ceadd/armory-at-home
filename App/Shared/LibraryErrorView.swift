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
                    Button("Show Library in Finder") { NSWorkspace.shared.activateFileViewerSelecting([LibraryFiles.storeURL]) }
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
        LibraryFiles.moveAside()
        movedAside = true
    }
}

enum LibraryFiles {
    static var storeURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "ArmoryAtHome.store")
    }

    static func moveAside() {
        let stamp = AutoBackupStamp.now
        for suffix in ["", "-shm", "-wal"] {
            let url = URL(fileURLWithPath: storeURL.path + suffix)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let dest = URL(fileURLWithPath: storeURL.deletingPathExtension().path + " (unopened \(stamp)).store" + suffix)
            try? FileManager.default.moveItem(at: url, to: dest)
        }
    }
}

private enum AutoBackupStamp {
    static var now: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HHmm"
        return f.string(from: .now)
    }
}
