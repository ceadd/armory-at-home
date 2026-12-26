import AppKit
import ArmoryKit
import SwiftUI
import UniformTypeIdentifiers

enum AttachmentError: LocalizedError {
    case tooLarge(String), unreadable(String), wrongType(String)
    var errorDescription: String? {
        switch self {
        case let .tooLarge(name): "“\(name)” is larger than 50 MB."
        case let .unreadable(name): "“\(name)” couldn't be read."
        case let .wrongType(name): "“\(name)” isn't a photo or PDF."
        }
    }
}

enum Attachments {
    static let maxBytes = 50 * 1024 * 1024

    /// Copies a file the user picked or dropped into a new attachment.
    static func make(from url: URL, kind: AttachmentKind) throws -> FileAttachment {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        let type = UTType(filenameExtension: url.pathExtension)
        let isImage = type?.conforms(to: .image) ?? false
        let isPDF = type?.conforms(to: .pdf) ?? false
        guard kind == .photo ? isImage : (isImage || isPDF) else { throw AttachmentError.wrongType(name) }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= maxBytes else { throw AttachmentError.tooLarge(name) }
        guard let data = try? Data(contentsOf: url) else { throw AttachmentError.unreadable(name) }
        let a = FileAttachment()
        a.kind = kind
        a.filename = FileAttachment.safeFilename(name)
        a.setData(data)
        a.addedAt = .now
        return a
    }

    /// Writes an attachment to a temporary file so Quick Look can show it.
    static func temporaryURL(for a: FileAttachment) -> URL? {
        guard !a.isGone, let data = a.contents else { return nil }
        let dir = FileManager.default.temporaryDirectory.appending(path: "QuickLook-\(a.id.uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: FileAttachment.safeFilename(a.filename))
        do { try data.write(to: url) } catch { return nil }
        return url
    }
}

/// A small image from attachment data (or a placeholder glyph).
struct AttachmentImage: View {
    let data: Data?
    var placeholder = "scope"
    /// Set for large images so they're decoded once, not on every redraw.
    var cacheKey: String?

    private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 24
        return c
    }()

    private var image: NSImage? {
        guard let data else { return nil }
        guard let cacheKey else { return NSImage(data: data) }
        if let hit = Self.cache.object(forKey: cacheKey as NSString) { return hit }
        guard let made = NSImage(data: data) else { return nil }
        Self.cache.setObject(made, forKey: cacheKey as NSString)
        return made
    }

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().scaledToFill()
        } else {
            Image(systemName: placeholder)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
    }
}
