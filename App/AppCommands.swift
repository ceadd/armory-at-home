import ArmoryKit
import SwiftUI

struct AppCommands: Commands {
    let state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Armory At Home") { openWindow(id: "about") }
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
