import SwiftUI

enum ScreenshotRoute: String {
    case overview, firearm, ammo, gear, purchases, purchaseSheet, rangeTripSheet
}

/// Command-line switches: `-demo` loads sample data into a temporary library with its own settings (see `AppStorageSpace`); `-screenshotRoute <route>` opens a screen for README shots.
struct LaunchOptions {
    let demo: Bool
    let screenshotRoute: ScreenshotRoute?
    /// `-appearance light|dark` forces a color scheme (README screenshots).
    let appearance: ColorScheme?

    static let current: LaunchOptions = {
        let args = ProcessInfo.processInfo.arguments
        var route: ScreenshotRoute?
        if let i = args.firstIndex(of: "-screenshotRoute"), i + 1 < args.count {
            route = ScreenshotRoute(rawValue: args[i + 1])
        }
        var appearance: ColorScheme?
        if let i = args.firstIndex(of: "-appearance"), i + 1 < args.count {
            appearance = args[i + 1] == "dark" ? .dark : (args[i + 1] == "light" ? .light : nil)
        }
        return LaunchOptions(demo: args.contains("-demo") || AppStorageSpace.isDemoBuild, screenshotRoute: route, appearance: appearance)
    }()
}
