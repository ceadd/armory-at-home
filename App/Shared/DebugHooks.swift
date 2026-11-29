#if DEBUG
import AppKit
import ArmoryKit
import SwiftData

/// Debug builds only, used to check the interface with demo data.
enum DebugHooks {
    private static func value(_ flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// `-testPhotos` (with `-demo`) gives the first firearm three numbered, coloured photos.
    @MainActor static func addTestPhotos(_ context: ModelContext) {
        guard LaunchOptions.current.demo, ProcessInfo.processInfo.arguments.contains("-testPhotos"),
              let gun = try? context.fetch(FetchDescriptor<Firearm>()).min(by: { $0.displayName < $1.displayName }) else { return }
        for (i, color) in [NSColor.systemRed, .systemGreen, .systemBlue].enumerated() {
            let image = NSImage(size: NSSize(width: 800, height: 500), flipped: false) { rect in
                color.setFill()
                rect.fill()
                ("\(i + 1)" as NSString).draw(at: NSPoint(x: 330, y: 130),
                    withAttributes: [.font: NSFont.boldSystemFont(ofSize: 240), .foregroundColor: NSColor.white])
                return true
            }
            guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
            let a = FileAttachment()
            a.kind = .photo
            a.filename = "test\(i + 1).png"
            a.setData(png)
            a.sortOrder = i
            context.insert(a)
            a.firearm = gun
        }
        try? context.save()
    }

    /// `-testWindowWidth 980` sizes the main window, to check narrow layouts.
    @MainActor static func applyWindowWidth() {
        guard let width = value("-testWindowWidth").flatMap(Double.init) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.windows.first { $0.canBecomeMain }?.setContentSize(NSSize(width: width, height: 620))
        }
    }
}
#endif
