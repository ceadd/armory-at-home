import Foundation
import SwiftData

@Model public final class Firearm {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var make: String = ""
    public var model: String = ""
    public var nickname: String = ""
    public var typeRaw: String = FirearmType.rifle.rawValue
    public var actionRaw: String = FirearmAction.boltAction.rawValue
    public var calibers: [Caliber]? = []
    public var serialNumber: String = ""
    public var classificationRaw: String = Classification.nonRestricted.rawValue
    public var barrelLength: String = ""
    /// Year of manufacture, when known.
    public var yearMade: Int?
    public var condition: String = ""
    public var storageLocation: String = ""
    public var acquiredDate: Date?
    public var acquiredFrom: String = ""
    public var cost: CostBreakdown?
    public var estimatedValue: Decimal?
    public var valueUpdatedAt: Date?
    public var statusRaw: String = FirearmStatus.owned.rawValue
    public var soldDate: Date?
    public var soldPrice: Decimal?
    public var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \FileAttachment.firearm)
    public var attachments: [FileAttachment]? = []
    @Relationship(deleteRule: .nullify, inverse: \GearItem.firearm)
    public var gear: [GearItem]? = []
    @Relationship(deleteRule: .nullify, inverse: \RangeTripEntry.firearm)
    public var tripEntries: [RangeTripEntry]? = []

    public init() {}

    public var type: FirearmType {
        get { FirearmType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }
    public var action: FirearmAction {
        get { FirearmAction(rawValue: actionRaw) ?? .other }
        set { actionRaw = newValue.rawValue }
    }
    public var classification: Classification {
        get { Classification(rawValue: classificationRaw) ?? .notApplicable }
        set { classificationRaw = newValue.rawValue }
    }
    public var status: FirearmStatus {
        get { FirearmStatus(rawValue: statusRaw) ?? .owned }
        set { statusRaw = newValue.rawValue }
    }

    public var displayName: String {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        if !nick.isEmpty { return nick }
        let name = "\(make) \(model)".trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Untitled firearm" : name
    }

    public var photos: [FileAttachment] {
        (attachments ?? []).filter { $0.kind == .photo }.sorted { ($0.sortOrder, $0.addedAt) < ($1.sortOrder, $1.addedAt) }
    }
    /// The position a newly added photo takes: after all the others.
    public var nextPhotoOrder: Int { (photos.map(\.sortOrder).max() ?? -1) + 1 }

    /// Moves a photo to `index` (0 makes it the cover) and renumbers the rest.
    public func movePhoto(_ id: UUID, to index: Int) {
        var ordered = photos
        guard let from = ordered.firstIndex(where: { $0.id == id }) else { return }
        let photo = ordered.remove(at: from)
        ordered.insert(photo, at: Swift.min(Swift.max(index, 0), ordered.count))
        for (position, p) in ordered.enumerated() { p.sortOrder = position }
    }

    /// Deletes a photo for good and renumbers the rest.
    public func removePhoto(_ photo: FileAttachment, in context: ModelContext) {
        let remaining = photos.filter { $0.id != photo.id }
        photo.firearm = nil
        context.delete(photo)
        for (position, p) in remaining.enumerated() { p.sortOrder = position }
    }
    public var documents: [FileAttachment] {
        (attachments ?? []).filter { $0.kind == .document }.sorted { $0.addedAt < $1.addedAt }
    }
    public var paidTotal: Decimal { cost?.total ?? 0 }
    public var sortedCalibers: [Caliber] { (calibers ?? []).sorted { $0.name < $1.name } }
    public var roundsFired: Int { (tripEntries ?? []).reduce(0) { $0 + $1.rounds } }
}
