import Foundation
import SwiftData

@Model public final class FileAttachment {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var kindRaw: String = AttachmentKind.photo.rawValue
    public var filename: String = ""
    @Attribute(.externalStorage) public var data: Data?
    public var addedAt: Date = Date.now
    public var firearm: Firearm?
    public var lot: AmmoLot?
    public var gear: GearItem?

    public init() {}

    public var kind: AttachmentKind {
        get { AttachmentKind(rawValue: kindRaw) ?? .document }
        set { kindRaw = newValue.rawValue }
    }
}
