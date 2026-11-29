import Foundation
import SwiftData

@Model public final class GearItem {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var name: String = ""
    public var category: String = ""
    public var firearm: Firearm?
    public var purchaseDate: Date = Date.now
    public var store: String = ""
    public var cost: CostBreakdown?
    /// What it would sell for today; when nil, it counts at what was paid.
    public var estimatedValue: Decimal?
    public var valueUpdatedAt: Date?
    public var notes: String = ""
    /// How many of this item (e.g. 3 magazines bought together).
    public var quantity: Int = 1
    /// Magazine capacity in rounds, when known.
    public var capacity: Int?
    /// Came with the firearm: no separate purchase or price.
    public var includedWithFirearm: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \FileAttachment.gear)
    public var attachments: [FileAttachment]? = []

    public init() {}

    public var paidTotal: Decimal { includedWithFirearm ? 0 : (cost?.total ?? 0) }
    public var currentValue: Decimal { estimatedValue ?? paidTotal }
    public var isMagazine: Bool { category.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Magazines") == .orderedSame }
    /// Price of one item; nil when it came with the firearm or has no price.
    public var pricePerItem: Decimal? {
        guard !includedWithFirearm, let total = cost?.total else { return nil }
        return (total / Decimal(max(quantity, 1))).roundedToCents()
    }
    public var photos: [FileAttachment] { (attachments ?? []).filter { $0.kind == .photo }.sorted { $0.addedAt < $1.addedAt } }
    public var documents: [FileAttachment] { (attachments ?? []).filter { $0.kind == .document }.sorted { $0.addedAt < $1.addedAt } }
}
