import Foundation

public struct ActivityItem: Identifiable, Equatable {
    public let id: UUID
    public let date: Date
    public let title: String
    public let detail: String
    /// Rounds added (+) or used (−); nil for non-ammo activity.
    public let roundsDelta: Int?
}

public enum ActivityFeed {
    public static func recent(firearms: [Firearm], lots: [AmmoLot], trips: [RangeTrip], adjustments: [StockAdjustment], gear: [GearItem] = [], limit: Int) -> [ActivityItem] {
        var items: [ActivityItem] = []
        items += firearms.map {
            ActivityItem(id: $0.id, date: $0.createdAt, title: "Added \($0.displayName)",
                         detail: $0.sortedCalibers.map(\.name).joined(separator: ", "), roundsDelta: nil)
        }
        items += lots.map {
            ActivityItem(id: $0.id, date: $0.purchaseDate,
                         title: "Purchased \($0.caliber?.name ?? "ammo") · \($0.quantityPurchased.formatted()) rds",
                         detail: $0.product, roundsDelta: $0.quantityPurchased)
        }
        items += trips.map { trip in
            let names = Array(Set((trip.entries ?? []).compactMap { $0.caliber?.name })).sorted()
            return ActivityItem(id: trip.id, date: trip.date,
                                title: "Range trip · \(names.isEmpty ? "no ammo" : names.joined(separator: ", "))",
                                detail: trip.location, roundsDelta: -trip.totalRounds)
        }
        items += adjustments.map {
            ActivityItem(id: $0.id, date: $0.date, title: "Adjusted \($0.lot?.product ?? "ammo")",
                         detail: $0.reason, roundsDelta: $0.delta)
        }
        items += gear.map {
            ActivityItem(id: $0.id, date: $0.purchaseDate, title: "\($0.includedWithFirearm ? "Added" : "Bought") \($0.name.isEmpty ? "gear" : $0.name)",
                         detail: $0.category, roundsDelta: nil)
        }
        return Array(items.sorted { $0.date > $1.date }.prefix(limit))
    }
}
