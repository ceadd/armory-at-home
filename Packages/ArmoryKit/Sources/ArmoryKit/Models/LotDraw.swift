import Foundation
import SwiftData

/// Rounds a range-trip entry took from a specific lot. Keeps its cost even if the lot is deleted.
@Model public final class LotDraw {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var lot: AmmoLot?
    public var entry: RangeTripEntry?
    public var rounds: Int = 0
    public var costPerRoundAtTime: Decimal = 0

    public init() {}
}
