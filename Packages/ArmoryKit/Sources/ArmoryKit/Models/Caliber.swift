import Foundation
import SwiftData

@Model public final class Caliber {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var name: String = ""
    public var colorIndex: Int = 0
    /// How many rounds the owner wants on hand. 0 means no target.
    public var targetRounds: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \Firearm.calibers)
    public var firearms: [Firearm]? = []
    @Relationship(deleteRule: .nullify, inverse: \AmmoLot.caliber)
    public var lots: [AmmoLot]? = []
    @Relationship(deleteRule: .nullify, inverse: \RangeTripEntry.caliber)
    public var tripEntries: [RangeTripEntry]? = []

    public init() {}

    /// True while firearms, purchases or range trips refer to this caliber (it can't be deleted then).
    public var isInUse: Bool { !(firearms ?? []).isEmpty || !(lots ?? []).isEmpty || !(tripEntries ?? []).isEmpty }

    public var roundsOnHand: Int { (lots ?? []).reduce(0) { $0 + $1.quantityRemaining } }
}
