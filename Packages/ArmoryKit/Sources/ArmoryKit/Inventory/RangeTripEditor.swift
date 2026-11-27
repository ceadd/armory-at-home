import Foundation
import SwiftData

public struct TripLine: Equatable {
    public var firearm: Firearm?
    public var caliber: Caliber
    public var rounds: Int

    public init(firearm: Firearm?, caliber: Caliber, rounds: Int) {
        self.firearm = firearm
        self.caliber = caliber
        self.rounds = rounds
    }

    public static func == (lhs: TripLine, rhs: TripLine) -> Bool {
        lhs.firearm?.id == rhs.firearm?.id && lhs.caliber.id == rhs.caliber.id && lhs.rounds == rhs.rounds
    }
}

@MainActor public enum RangeTripEditor {
    /// Replaces the trip's entries with `lines`, drawing rounds oldest-lot-first.
    /// Rounds that came from purchases since deleted keep their recorded cost; only extra rounds are drawn.
    /// If stock is short for any caliber, nothing changes and the error is thrown.
    public static func save(_ trip: RangeTrip, lines: [TripLine], in context: ModelContext) throws {
        if lines.contains(where: { $0.rounds <= 0 }) { throw InventoryError.invalidRounds }

        let oldEntries = (trip.entries ?? []).sorted { $0.createdAt < $1.createdAt }
        // Nothing about what was shot changed (e.g. only the date or location): keep the draws as they are.
        let unchanged = oldEntries.count == lines.count && zip(oldEntries, lines).allSatisfy { e, l in
            e.firearm?.id == l.firearm?.id && e.caliber?.id == l.caliber.id && e.rounds == l.rounds
        }
        if unchanged && trip.modelContext != nil {
            try context.save()
            return
        }

        let oldDraws = oldEntries.flatMap { $0.draws ?? [] }
        let liveDraws = oldDraws.filter { $0.lot != nil }
        // Draws whose purchase was deleted can't be put back; keep them per caliber.
        var orphans: [UUID: [LotDraw]] = [:]
        for entry in oldEntries {
            guard let cid = entry.caliber?.id else { continue }
            orphans[cid, default: []] += (entry.draws ?? []).filter { $0.lot == nil }
        }
        Inventory.revert(liveDraws)

        // Check every caliber against stock (lines sharing a caliber count together).
        var requested: [UUID: (caliber: Caliber, rounds: Int)] = [:]
        for line in lines {
            requested[line.caliber.id, default: (line.caliber, 0)].rounds += line.rounds
        }
        for (id, request) in requested {
            let kept = (orphans[id] ?? []).reduce(0) { $0 + $1.rounds }
            let needed = max(request.rounds - kept, 0)
            let available = Inventory.availableRounds(in: request.caliber.lots ?? [])
            if needed > available {
                Inventory.reapply(liveDraws)
                throw InventoryError.insufficientRounds(caliber: request.caliber.name, available: available + kept, requested: request.rounds)
            }
        }

        if trip.modelContext == nil { context.insert(trip) }
        // Detach the orphan draws so deleting the old entries doesn't delete them.
        for draws in orphans.values { for d in draws { d.entry = nil } }
        trip.entries = []
        for entry in oldEntries { context.delete(entry) }

        for line in lines {
            let entry = RangeTripEntry()
            entry.firearm = line.firearm
            entry.caliber = line.caliber
            entry.rounds = line.rounds
            context.insert(entry)
            entry.trip = trip
            var remaining = line.rounds
            // Reuse rounds from deleted purchases first, at their recorded cost.
            while remaining > 0, var pool = orphans[line.caliber.id], !pool.isEmpty {
                let d = pool.removeFirst()
                if d.rounds > remaining {
                    d.rounds = remaining
                }
                remaining -= d.rounds
                d.entry = entry
                orphans[line.caliber.id] = pool
            }
            if remaining > 0 {
                let draws = try Inventory.draw(remaining, caliberName: line.caliber.name, from: line.caliber.lots ?? [])
                for draw in draws {
                    context.insert(draw)
                    draw.entry = entry
                }
            }
        }
        // Orphan rounds no longer used by any line are dropped.
        for draws in orphans.values { for d in draws where d.entry == nil { context.delete(d) } }
        try context.save()
    }

    /// Deletes the trip and puts its rounds back into the lots they came from.
    public static func delete(_ trip: RangeTrip, in context: ModelContext) throws {
        Inventory.revert((trip.entries ?? []).flatMap { $0.draws ?? [] })
        context.delete(trip)
        try context.save()
    }
}
