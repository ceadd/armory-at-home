#if DEBUG
import AppKit
import ArmoryKit
import SwiftData
import os

/// Debug builds only, used to check the interface with demo data.
enum DebugHooks {
    static func value(_ flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// `-testPhotos` (with `-demo`) gives the first firearm three numbered, coloured photos.
    @MainActor static func addTestPhotos(_ context: ModelContext) {
        guard LaunchOptions.current.demo, ProcessInfo.processInfo.arguments.contains("-testPhotos"),
              ProcessInfo.processInfo.arguments.contains("-testLargePhotos") == false,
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

    /// `-testLargePhotos` (with `-demo`) gives every firearm three 24-megapixel photos, like an iPhone takes.
    @MainActor static func addLargePhotos(_ context: ModelContext) {
        guard LaunchOptions.current.demo, ProcessInfo.processInfo.arguments.contains("-testLargePhotos"),
              let guns = try? context.fetch(FetchDescriptor<Firearm>()), let jpeg = noiseJPEG(width: 5712, height: 4284) else { return }
        for gun in guns {
            for i in 0..<3 {
                let a = FileAttachment()
                a.kind = .photo
                a.filename = "large\(i + 1).jpg"
                a.setData(jpeg)
                a.sortOrder = i
                context.insert(a)
                a.firearm = gun
            }
        }
        try? context.save()
    }

    /// `-testFiles` (with `-demo`) puts two photos and a receipt in the demo folder, for tests to pick in the app's file panels.
    static func writeTestFiles() throws {
        guard LaunchOptions.current.demo, ProcessInfo.processInfo.arguments.contains("-testFiles") else { return }
        let dir = AppStorageSpace.folder.appending(path: "Files")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let large = ProcessInfo.processInfo.arguments.contains("-testLargePhotos")
        let jpeg = noiseJPEG(width: large ? 5712 : 800, height: large ? 4284 : 600)
        try jpeg?.write(to: dir.appending(path: "photo1.jpg"))
        try jpeg?.write(to: dir.appending(path: "photo2.jpg"))
        var box = CGRect(x: 0, y: 0, width: 300, height: 400)
        guard let pdf = CGContext(dir.appending(path: "receipt.pdf") as CFURL, mediaBox: &box, nil) else { return }
        pdf.beginPDFPage(nil)
        pdf.fill(CGRect(x: 40, y: 200, width: 200, height: 60))
        pdf.endPDFPage()
        pdf.closePDF()
    }

    /// Fine grain over a gradient, so the file is a realistic few megabytes.
    private static func noiseJPEG(width: Int, height: Int) -> Data? {
        var seed: UInt32 = 7
        var px = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let grain = Int(seed >> 29)
                let i = (y * width + x) * 4
                px[i] = UInt8(clamping: x * 200 / width + grain); px[i + 1] = UInt8(clamping: y * 200 / height + grain); px[i + 2] = UInt8(clamping: 90 + grain)
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }

    /// `-testUpdateAfter <seconds>` (with `-demo`) shows the update window then, as if a check had just found a new version.
    @MainActor static func offerTestUpdate(_ updates: UpdateController) async {
        guard LaunchOptions.current.demo, let seconds = value("-testUpdateAfter").flatMap(Double.init) else { return }
        try? await Task.sleep(for: .seconds(seconds))
        updates.available = UpdateInfo(version: "99.0.0", notes: "Test update.", downloadURL: nil, pageURL: UpdateChecker.repositoryURL)
    }

    /// `-stallLog <file>` writes a line each time the main thread is stuck for more than a quarter of a second (the app looks frozen).
    static func startStallMonitor() {
        guard let path = value("-stallLog") else { return }
        FileManager.default.createFile(atPath: path, contents: nil)
        Thread.detachNewThread {
            let start = Date.now
            while true {
                let sent = Date.now
                let answered = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let stuck = Date.now.timeIntervalSince(sent)
                if stuck > 0.25 {
                    let line = String(format: "%.1f s: main thread stuck for %.2f s\n", sent.timeIntervalSince(start), stuck)
                    ArmoryLog.library.error("\(line, privacy: .public)")
                    if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
                }
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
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
