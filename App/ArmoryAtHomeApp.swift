import ArmoryKit
import SwiftData
import SwiftUI

@main
struct ArmoryAtHomeApp: App {
    @State private var state = AppState()
    private let container: ModelContainer

    init() {
        let options = LaunchOptions.current
        do {
            container = try ArmoryStore.makeContainer(inMemory: options.demo)
            try ArmoryStore.seedTaxPresetsIfNeeded(container.mainContext)
            if options.demo {
                try DemoLibrary.populate(container.mainContext, now: .now)
            }
        } catch {
            fatalError("Armory At Home couldn't open its library: \(error.localizedDescription)")
        }
    }

    var body: some Scene {
        Window("Armory At Home", id: "main") {
            RootView()
                .frame(minWidth: 980, minHeight: 620)
                .environment(state)
                .preferredColorScheme(LaunchOptions.current.appearance)
        }
        .defaultSize(width: LaunchOptions.current.screenshotRoute == nil ? 1280 : 1440,
                     height: LaunchOptions.current.screenshotRoute == nil ? 820 : 900)
        .modelContainer(container)
        .commands { AppCommands(state: state) }

        Window("About Armory At Home", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)

        Settings {
            SettingsView()
                .modelContainer(container)
                .environment(state)
        }
    }
}
