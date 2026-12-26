import AppKit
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
        AppStorageSpace.refuseDemoInRealApp()
        let options = LaunchOptions.current
        var opened: ModelContainer?
        var failure: String?
        do {
            let c: ModelContainer
            ArmoryLog.library.notice("Opening library: start (version \(AppInfo.version, privacy: .public), demo \(options.demo, privacy: .public))")
            if options.demo { try AppStorageSpace.prepareDemo() } else { LibraryLocation.migrateFromSandboxIfNeeded() }
            c = try ArmoryStore.makeContainer(url: LibraryLocation.storeURL)
            LibraryWatcher.start()
            try ArmoryStore.seedTaxPresetsIfNeeded(c.mainContext)
            try? ArmoryStore.backfillAttachmentInfo(c.mainContext)
            if options.demo { try DemoLibrary.populate(c.mainContext, now: .now) }
            #if DEBUG
            DebugHooks.addTestPhotos(c.mainContext)
            DebugHooks.addLargePhotos(c.mainContext)
            try DebugHooks.writeTestFiles()
            #endif
            opened = c
            ArmoryLog.library.notice("Opening library: done")
        } catch {
            ArmoryLog.library.fault("Opening library: failed (\(ArmoryLog.code(error), privacy: .public))")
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
        // A demo leaves these alone: they may belong to the real app, which could be backing up right now.
        if !options.demo { Self.cleanUpTemporaryFiles() }
        #if DEBUG
        DebugHooks.startStallMonitor()
        #endif
    }

    /// Quick Look copies of receipts, and leftovers from updates and relaunches, from earlier sessions.
    private static func cleanUpTemporaryFiles() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        let items = (try? fm.contentsOfDirectory(atPath: tmp.path)) ?? []
        let hourAgo = Date.now.addingTimeInterval(-3600)
        for name in items {
            let url = tmp.appending(path: name)
            if name.hasPrefix("QuickLook-") || name.hasPrefix("ArmoryBackup-") {
                try? fm.removeItem(at: url)
            } else if name.hasPrefix("ArmoryUpdate-") || name.hasPrefix("ArmoryRelaunch-") {
                // Leave anything recent alone: its script may still be finishing.
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if modified < hourAgo { try? fm.removeItem(at: url) }
            }
        }
    }

    var body: some Scene {
        Window("Armory At Home", id: "main") {
            Group {
                if let libraryError {
                    LibraryErrorView(message: libraryError)
                } else if state.isRestoring {
                    RestoringView()
                } else {
                    RootView()
                }
            }
                .frame(minWidth: 980, minHeight: 620)
                .environment(state)
                .environment(updates)
                .defaultAppStorage(AppStorageSpace.defaults)
                .preferredColorScheme(LaunchOptions.current.appearance)
                #if DEBUG
                .task { await DebugHooks.offerTestUpdate(updates) }
                #endif
                .task {
                    guard !LaunchOptions.current.demo, libraryError == nil else { return }
                    state.offerNewerLegacyLibrary = LibraryLocation.legacyChangedSinceMove
                    if let reason = LibraryLocation.switchFailure {
                        let alert = NSAlert()
                        alert.messageText = "Couldn't switch to the older copy"
                        alert.informativeText = "\(reason) Your current library is still here, unchanged."
                        alert.runModal()
                    }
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
            Group {
                if state.isRestoring { RestoringView().frame(width: 600, height: 460) } else { SettingsView() }
            }
                .defaultAppStorage(AppStorageSpace.defaults)
                .modelContainer(container)
                .environment(state)
                .environment(updates)
        }
    }
}
