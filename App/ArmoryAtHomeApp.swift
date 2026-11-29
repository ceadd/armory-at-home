import ArmoryKit
import SwiftData
import SwiftUI

@main
struct ArmoryAtHomeApp: App {
    @State private var state = AppState()
    @State private var updates = UpdateController()
    private let container: ModelContainer
    private let autoBackup: AutoBackupController?
    private let libraryError: String?

    init() {
        let options = LaunchOptions.current
        var opened: ModelContainer?
        var failure: String?
        do {
            let c: ModelContainer
            if options.demo {
                c = try ArmoryStore.makeContainer(inMemory: true)
            } else {
                LibraryLocation.migrateFromSandboxIfNeeded()
                c = try ArmoryStore.makeContainer(url: LibraryLocation.storeURL)
            }
            try ArmoryStore.seedTaxPresetsIfNeeded(c.mainContext)
            try? ArmoryStore.backfillAttachmentInfo(c.mainContext)
            if options.demo { try DemoLibrary.populate(c.mainContext, now: .now) }
            #if DEBUG
            DebugHooks.addTestPhotos(c.mainContext)
            #endif
            opened = c
        } catch {
            failure = error.localizedDescription
        }
        if let opened {
            container = opened
            autoBackup = options.demo ? nil : AutoBackupController(container: opened)
        } else {
            // Don't crash: show a recovery screen over an empty in-memory library.
            container = try! ArmoryStore.makeContainer(inMemory: true)
            autoBackup = nil
        }
        libraryError = failure
        Self.cleanUpTemporaryFiles()
    }

    /// Quick Look copies of receipts from earlier sessions.
    private static func cleanUpTemporaryFiles() {
        let tmp = FileManager.default.temporaryDirectory
        let items = (try? FileManager.default.contentsOfDirectory(atPath: tmp.path)) ?? []
        for name in items where name.hasPrefix("QuickLook-") || name.hasPrefix("ArmoryBackup-") {
            try? FileManager.default.removeItem(at: tmp.appending(path: name))
        }
    }

    var body: some Scene {
        Window("Armory At Home", id: "main") {
            Group {
                if let libraryError {
                    LibraryErrorView(message: libraryError)
                } else {
                    RootView()
                }
            }
                .frame(minWidth: 980, minHeight: 620)
                .environment(state)
                .environment(updates)
                .preferredColorScheme(LaunchOptions.current.appearance)
                .task {
                    guard !LaunchOptions.current.demo, libraryError == nil else { return }
                    state.offerNewerLegacyLibrary = LibraryLocation.legacyChangedSinceMove
                    autoBackup?.start()
                    updates.checkOnLaunch()
                }
        }
        .defaultSize(width: LaunchOptions.current.screenshotRoute == nil ? 1280 : 1440,
                     height: LaunchOptions.current.screenshotRoute == nil ? 820 : 900)
        .defaultLaunchBehavior(.presented)
        .modelContainer(container)
        .commands { AppCommands(state: state, container: container, updates: updates, libraryOpen: libraryError == nil) }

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
