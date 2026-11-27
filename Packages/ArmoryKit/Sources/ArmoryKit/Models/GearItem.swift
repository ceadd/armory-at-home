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
    public var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \FileAttachment.gear)
    public var attachments: [FileAttachment]? = []

    public init() {}
}
