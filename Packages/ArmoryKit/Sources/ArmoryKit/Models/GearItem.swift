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

    @Relationship(deleteRule: .cascade, inverse: \FileAttachment.gear)
    public var attachments: [FileAttachment]? = []

    public init() {}

    public var paidTotal: Decimal { cost?.total ?? 0 }
    public var currentValue: Decimal { estimatedValue ?? paidTotal }
    public var photos: [FileAttachment] { (attachments ?? []).filter { $0.kind == .photo }.sorted { $0.addedAt < $1.addedAt } }
    public var documents: [FileAttachment] { (attachments ?? []).filter { $0.kind == .document }.sorted { $0.addedAt < $1.addedAt } }
}
