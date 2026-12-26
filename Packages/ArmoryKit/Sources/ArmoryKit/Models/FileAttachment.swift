import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers

@Model public final class FileAttachment {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var kindRaw: String = AttachmentKind.photo.rawValue
    public var filename: String = ""
    @Attribute(.externalStorage) public var data: Data?
    /// Small JPEG preview for lists (photos only), so full images aren't loaded to draw a row.
    public var thumbnail: Data?
    /// Size of `data`, so showing it doesn't load the file.
    public var byteCount: Int = 0
    public var addedAt: Date = Date.now
    /// Position among a firearm's photos (0 = cover). Equal values fall back to `addedAt`.
    public var sortOrder: Int = 0
    public var firearm: Firearm?
    public var lot: AmmoLot?
    public var gear: GearItem?

    public init() {}

    /// Stores the file and its size, plus a small preview for photos.
    public func setData(_ newData: Data?) {
        setData(newData, thumbnail: kind == .photo ? newData.flatMap { Self.makeThumbnail(from: $0) } : nil)
    }

    /// The same, with a preview that was already made.
    func setData(_ newData: Data?, thumbnail newThumbnail: Data?) {
        data = newData
        byteCount = newData?.count ?? 0
        thumbnail = newThumbnail
    }

    /// The photo or document itself, or nil if its file is missing. Use this instead of `data`:
    /// for a missing file, macOS 27 returns the reference to it (a 2, the file's name, a 0) as if it were the contents.
    public var contents: Data? {
        guard let data else { return nil }
        if data.count == 38, data.first == 2, data.last == 0,
           let name = String(data: data.dropFirst().dropLast(), encoding: .utf8), UUID(uuidString: name) != nil { return nil }
        return data
    }

    /// A JPEG no larger than `maxPixel` on its longest side, or nil if the data isn't an image.
    public static func makeThumbnail(from data: Data, maxPixel: Int = 256) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// A plain file name with any folders, "..", or separators removed.
    public static func safeFilename(_ name: String) -> String {
        let last = name.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? ""
        let trimmed = last.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.allSatisfy({ $0 == "." }) ? "Attachment" : trimmed
    }

    public var kind: AttachmentKind {
        get { AttachmentKind(rawValue: kindRaw) ?? .document }
        set { kindRaw = newValue.rawValue }
    }
}
