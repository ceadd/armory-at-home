import Foundation

public enum PurchaseKind: String, CaseIterable, Sendable, Identifiable {
    case firearm, ammo, gear
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .firearm: "Firearms"
        case .ammo: "Ammunition"
        case .gear: "Gear"
        }
    }
}

public struct PurchaseEntry: Identifiable, Equatable {
    public let id: UUID
    public let kind: PurchaseKind
    public let title: String
    public let date: Date
    public let total: Decimal
    public let tax: Decimal
}

public enum PurchaseLedger {
    /// Everything bought, newest first.
    public static func entries(firearms: [Firearm], lots: [AmmoLot], gear: [GearItem]) -> [PurchaseEntry] {
        var all: [PurchaseEntry] = []
        all += firearms.map {
            PurchaseEntry(id: $0.id, kind: .firearm, title: $0.displayName, date: $0.acquiredDate ?? $0.createdAt,
                          total: $0.cost?.total ?? 0, tax: $0.cost?.taxTotal ?? 0)
        }
        all += lots.map {
            let caliber = $0.caliber?.name ?? "Ammo"
            let title = $0.product.isEmpty ? "\(caliber) · \($0.quantityPurchased) rds" : "\($0.product) · \(caliber)"
            return PurchaseEntry(id: $0.id, kind: .ammo, title: title, date: $0.purchaseDate,
                                 total: $0.cost?.total ?? 0, tax: $0.cost?.taxTotal ?? 0)
        }
        all += gear.filter { !$0.includedWithFirearm }.map {
            PurchaseEntry(id: $0.id, kind: .gear, title: $0.name.isEmpty ? "Gear" : $0.name, date: $0.purchaseDate,
                          total: $0.cost?.total ?? 0, tax: $0.cost?.taxTotal ?? 0)
        }
        return all.sorted { $0.date > $1.date }
    }

    public static func totals(_ entries: [PurchaseEntry], kind: PurchaseKind?, year: Int?, calendar: Calendar) -> (spent: Decimal, tax: Decimal) {
        entries
            .filter { kind == nil || $0.kind == kind }
            .filter { year == nil || calendar.component(.year, from: $0.date) == year }
            .reduce((Decimal(0), Decimal(0))) { ($0.0 + $1.total, $0.1 + $1.tax) }
    }
}
