import ArmoryKit
import SwiftData
import SwiftUI

struct AppCommands: Commands {
    let state: AppState
    let container: ModelContainer
    let updates: UpdateController
    let libraryOpen: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Armory At Home") { openWindow(id: "about") }
            Button("Check for Updates…") { Task { await updates.check(userInitiated: true) } }
        }
        CommandGroup(after: .saveItem) {
            Divider()
            Button("Back Up…") { BackupController.backUp(context: container.mainContext) }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(!libraryOpen)
            Button("Restore from Backup…") { BackupController.restore(context: container.mainContext, state: state) }
                .disabled(!libraryOpen)
        }
        CommandGroup(replacing: .newItem) {
            Button("New…") { state.addForCurrentSection() }
                .keyboardShortcut("n")
            Button("Log Range Trip…") { state.sheet = .rangeTrip(nil) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Log Purchase…") { state.sheet = .purchase(.ammo, nil) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }
        CommandGroup(after: .textEditing) {
            Button("Find") { state.focusSearchToken += 1 }
                .keyboardShortcut("f")
        }
        CommandMenu("Go") {
            ForEach(Array(SidebarItem.library.enumerated()), id: \.offset) { index, item in
                Button(item.title) { state.selection = item }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
        }
    }
}
