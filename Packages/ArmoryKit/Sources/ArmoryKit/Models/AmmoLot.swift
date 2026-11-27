import Foundation
import SwiftData

/// One ammo purchase. Rounds are used from the oldest lots first.
@Model public final class AmmoLot {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var caliber: Caliber?
    public var product: String = ""
    public var bulletWeight: String = ""
    public var ammoTypeRaw: String = AmmoType.fmj.rawValue
    public var quantityPurchased: Int = 0
    public var quantityRemaining: Int = 0
    public var roundsPerBox: Int = 0
    public var purchaseDate: Date = Date.now
    public var store: String = ""
    public var cost: CostBreakdown?
    public var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \FileAttachment.lot)
    public var attachments: [FileAttachment]? = []
    @Relationship(deleteRule: .nullify, inverse: \LotDraw.lot)
    public var draws: [LotDraw]? = []
    @Relationship(deleteRule: .cascade, inverse: \StockAdjustment.lot)
    public var adjustments: [StockAdjustment]? = []

    public init() {}

    public var ammoType: AmmoType {
        get { AmmoType(rawValue: ammoTypeRaw) ?? .other }
        set { ammoTypeRaw = newValue.rawValue }
    }

    /// Total paid (tax in) divided by rounds bought. Unrounded.
    public var costPerRound: Decimal {
        guard quantityPurchased > 0, let total = cost?.total else { return 0 }
        return total / Decimal(quantityPurchased)
    }

    public var remainingValue: Decimal { (Decimal(quantityRemaining) * costPerRound).roundedToCents() }
    public var roundsUsed: Int { quantityPurchased - quantityRemaining }

    /// Once range trips drew from this lot, its caliber is fixed (trip history depends on it).
    public var canChangeCaliber: Bool { (draws ?? []).isEmpty }

    public static let usedBeforeTrackingReason = "Used before it was added"

    /// For ammo bought a while ago: records how many rounds are left now without logging a range trip.
    /// Cost per round still divides the price by everything bought, so remaining value stays accurate.
    public func markUsedBeforeTracking(remaining: Int, in context: ModelContext) throws {
        guard remaining >= 0, remaining <= quantityRemaining else { throw ModelError.invalidRemaining(max: quantityRemaining) }
        let used = quantityRemaining - remaining
        guard used > 0 else { return }
        let adj = StockAdjustment()
        adj.delta = -used
        adj.reason = Self.usedBeforeTrackingReason
        adj.date = purchaseDate
        context.insert(adj)
        adj.lot = self
        quantityRemaining = remaining
    }

    /// Changes the purchased quantity, keeping the rounds already used.
    public func setQuantityPurchased(_ newValue: Int) throws {
        let used = roundsUsed
        guard newValue >= used else { throw ModelError.quantityBelowUsed(used: used) }
        quantityPurchased = newValue
        quantityRemaining = newValue - used
    }
}
