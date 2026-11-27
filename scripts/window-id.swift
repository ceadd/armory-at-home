// Prints the window ID of the main "Armory At Home" window (used by screenshots.sh).
import CoreGraphics
import Foundation

let owner = CommandLine.arguments.dropFirst().first ?? "Armory At Home"
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
let match = windows
    .filter { ($0[kCGWindowOwnerName as String] as? String) == owner && ($0[kCGWindowLayer as String] as? Int) == 0 }
    .max { a, b in
        let ra = a[kCGWindowBounds as String] as? [String: Double] ?? [:]
        let rb = b[kCGWindowBounds as String] as? [String: Double] ?? [:]
        return (ra["Width"] ?? 0) * (ra["Height"] ?? 0) < (rb["Width"] ?? 0) * (rb["Height"] ?? 0)
    }
if let id = match?[kCGWindowNumber as String] as? Int {
    print(id)
} else {
    FileHandle.standardError.write(Data("No window found for \(owner)\n".utf8))
    exit(1)
}
