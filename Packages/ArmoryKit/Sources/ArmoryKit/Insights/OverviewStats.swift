import Foundation

public enum StockStatus: Equatable, Sendable {
    case stocked, belowTarget, noTarget
}

public struct CaliberSummary: Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let colorIndex: Int
    public let rounds: Int
    public let target: Int
    public let status: StockStatus
    public let averageCostPerRound: Decimal
    public let value: Decimal
    public let firearmNames: [String]

    /// Rounds as a share of the target, 0…1 (1 when there is no target but rounds exist).
    public var fillFraction: Double {
        guard target > 0 else { return rounds > 0 ? 1 : 0 }
        return min(Double(rounds) / Double(target), 1)
    }
}

public enum AttentionItem: Equatable, Identifiable {
    case belowTarget(caliberID: UUID, name: String, rounds: Int, target: Int)
    case missingEstimate(firearmID: UUID, name: String)
    case staleValue(firearmID: UUID, name: String, updated: Date)
    case missingReceipt(firearmID: UUID, name: String)

    public var id: String {
        switch self {
        case let .belowTarget(id, _, _, _): "below-\(id)"
        case let .missingEstimate(id, _): "estimate-\(id)"
        case let .staleValue(id, _, _): "stale-\(id)"
        case let .missingReceipt(id, _): "receipt-\(id)"
        }
    }
}

public struct OverviewStats {
    public let collectionValue: Decimal
    public let paidTotal: Decimal
    public let firearmCount: Int
    public let classificationCounts: [Classification: Int]
    public let roundsOnHand: Int
    public let ammoValue: Decimal
    public let averageCostPerRound: Decimal
    public let calibers: [CaliberSummary]
    public let attention: [AttentionItem]
    public let gearValue: Decimal
    public let gearPaid: Decimal
    public let gearCount: Int
    /// Guns + ammo + gear.
    public var totalValue: Decimal { collectionValue + ammoValue + gearValue }

    static let staleAfter: TimeInterval = 365 * 86400

    public static func compute(firearms: [Firearm], calibers: [Caliber], gear: [GearItem] = [], now: Date) -> OverviewStats {
        let owned = firearms.filter { $0.status == .owned }
        let paid = owned.reduce(Decimal(0)) { $0 + $1.paidTotal }
        let value = owned.reduce(Decimal(0)) { $0 + ($1.estimatedValue ?? $1.paidTotal) }
        var classes: [Classification: Int] = [:]
        for g in owned { classes[g.classification, default: 0] += 1 }

        let summaries: [CaliberSummary] = calibers.map { c in
            let lots = c.lots ?? []
            let rounds = lots.reduce(0) { $0 + $1.quantityRemaining }
            let worth = lots.reduce(Decimal(0)) { $0 + $1.remainingValue }
            let status: StockStatus = c.targetRounds <= 0 ? .noTarget : (rounds >= c.targetRounds ? .stocked : .belowTarget)
            let names = (c.firearms ?? []).filter { $0.status == .owned }.map(\.displayName).sorted()
            return CaliberSummary(
                id: c.id, name: c.name, colorIndex: c.colorIndex, rounds: rounds, target: c.targetRounds,
                status: status, averageCostPerRound: rounds > 0 ? worth / Decimal(rounds) : 0,
                value: worth, firearmNames: names)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let totalRounds = summaries.reduce(0) { $0 + $1.rounds }
        let ammoValue = summaries.reduce(Decimal(0)) { $0 + $1.value }

        var attention: [AttentionItem] = summaries
            .filter { $0.status == .belowTarget }
            .map { .belowTarget(caliberID: $0.id, name: $0.name, rounds: $0.rounds, target: $0.target) }
        let byName = owned.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        attention += byName.filter { $0.estimatedValue == nil }.map { .missingEstimate(firearmID: $0.id, name: $0.displayName) }
        attention += byName.compactMap { g in
            guard g.estimatedValue != nil, let updated = g.valueUpdatedAt, now.timeIntervalSince(updated) > staleAfter else { return nil }
            return .staleValue(firearmID: g.id, name: g.displayName, updated: updated)
        }
        attention += byName.filter { $0.documents.isEmpty }.map { .missingReceipt(firearmID: $0.id, name: $0.displayName) }

        return OverviewStats(
            collectionValue: value, paidTotal: paid, firearmCount: owned.count, classificationCounts: classes,
            roundsOnHand: totalRounds, ammoValue: ammoValue,
            averageCostPerRound: totalRounds > 0 ? ammoValue / Decimal(totalRounds) : 0,
            calibers: summaries, attention: attention,
            gearValue: gear.reduce(Decimal(0)) { $0 + $1.currentValue },
            gearPaid: gear.reduce(Decimal(0)) { $0 + $1.paidTotal },
            gearCount: gear.count)
    }
}
