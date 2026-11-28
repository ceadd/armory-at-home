import Foundation
import SwiftData

@Model public final class RangeTrip {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var date: Date = Date.now
    public var location: String = ""
    public var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \RangeTripEntry.trip)
    public var entries: [RangeTripEntry]? = []

    public init() {}

    public var totalRounds: Int { (entries ?? []).reduce(0) { $0 + $1.rounds } }
    public var ammoCost: Decimal { (entries ?? []).reduce(0) { $0 + $1.ammoCost } }
}

@Model public final class RangeTripEntry {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var trip: RangeTrip?
    public var firearm: Firearm?
    public var caliber: Caliber?
    public var rounds: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \LotDraw.entry)
    public var draws: [LotDraw]? = []

    public init() {}

    public var ammoCost: Decimal {
        (draws ?? []).reduce(Decimal(0)) { $0 + Decimal($1.rounds) * $1.costPerRoundAtTime }.roundedToCents()
    }

    /// The ammo purchase this entry used, when all its rounds came from one (still existing) purchase.
    public var chosenLot: AmmoLot? {
        let lots = (draws ?? []).compactMap(\.lot)
        guard let first = lots.first, lots.count == (draws ?? []).count, lots.allSatisfy({ $0 === first }) else { return nil }
        return first
    }
}
