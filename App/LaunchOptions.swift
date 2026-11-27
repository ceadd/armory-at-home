import Foundation

enum ScreenshotRoute: String {
    case overview, firearm, ammo, purchases, purchaseSheet, rangeTripSheet
}

/// Command-line switches: `-demo` loads sample data into memory; `-screenshotRoute <route>` opens a screen for README shots.
struct LaunchOptions {
    let demo: Bool
    let screenshotRoute: ScreenshotRoute?

    static let current: LaunchOptions = {
        let args = ProcessInfo.processInfo.arguments
        var route: ScreenshotRoute?
        if let i = args.firstIndex(of: "-screenshotRoute"), i + 1 < args.count {
            route = ScreenshotRoute(rawValue: args[i + 1])
        }
        return LaunchOptions(demo: args.contains("-demo"), screenshotRoute: route)
    }()
}
