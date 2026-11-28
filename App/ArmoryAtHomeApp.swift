import ArmoryKit
import SwiftData
import SwiftUI

@main
struct ArmoryAtHomeApp: App {
    @State private var state = AppState()
    @State private var updates = UpdateController()
    private let container: ModelContainer
    private let autoBackup: AutoBackupController?

    init() {
        let options = LaunchOptions.current
        do {
            container = try ArmoryStore.makeContainer(inMemory: options.demo)
            try ArmoryStore.seedTaxPresetsIfNeeded(container.mainContext)
            if options.demo {
                try DemoLibrary.populate(container.mainContext, now: .now)
            }
            autoBackup = options.demo ? nil : AutoBackupController(container: container)
        } catch {
            fatalError("Armory At Home couldn't open its library: \(error.localizedDescription)")
        }
    }

    var body: some Scene {
        Window("Armory At Home", id: "main") {
            RootView()
                .frame(minWidth: 980, minHeight: 620)
                .environment(state)
                .environment(updates)
                .preferredColorScheme(LaunchOptions.current.appearance)
                .task {
                    guard !LaunchOptions.current.demo else { return }
                    autoBackup?.start()
                    updates.checkOnLaunch()
                }
        }
        .defaultSize(width: LaunchOptions.current.screenshotRoute == nil ? 1280 : 1440,
                     height: LaunchOptions.current.screenshotRoute == nil ? 820 : 900)
        .defaultLaunchBehavior(.presented)
        .modelContainer(container)
        .commands { AppCommands(state: state, container: container, updates: updates) }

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
                .environment(updates)
        }
    }
}
