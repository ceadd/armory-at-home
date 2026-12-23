import Foundation
import SwiftData

public struct TripLine: Equatable {
    public var firearm: Firearm?
    public var caliber: Caliber
    public var rounds: Int
    /// The exact ammo used. When nil, rounds come from the oldest purchases first.
    public var lot: AmmoLot?
    /// A row already on the trip whose recorded ammo and cost stay exactly as they are
    /// (its purchase was deleted, or it used more than one). Only its firearm can change.
    public var keeping: RangeTripEntry?

    public init(firearm: Firearm?, caliber: Caliber, rounds: Int, lot: AmmoLot? = nil, keeping: RangeTripEntry? = nil) {
        self.firearm = firearm
        self.caliber = caliber
        self.rounds = rounds
        self.lot = lot
        self.keeping = keeping
    }

    public static func == (lhs: TripLine, rhs: TripLine) -> Bool {
        lhs.firearm?.id == rhs.firearm?.id && lhs.caliber.id == rhs.caliber.id && lhs.rounds == rhs.rounds && lhs.lot?.id == rhs.lot?.id && lhs.keeping?.id == rhs.keeping?.id
    }
}

@MainActor public enum RangeTripEditor {
    /// Replaces the trip's entries with `lines`, drawing rounds oldest-lot-first.
    /// Rounds that came from purchases since deleted keep their recorded cost; only extra rounds are drawn.
    /// If stock is short for any caliber, nothing changes and the error is thrown.
    public static func save(_ trip: RangeTrip, lines: [TripLine], in context: ModelContext) throws {
        if lines.contains(where: { $0.rounds <= 0 }) { throw InventoryError.invalidRounds }

        let allEntries = (trip.entries ?? []).sorted { $0.createdAt < $1.createdAt }
        let keptIDs = lines.compactMap { $0.keeping?.id }
        guard Set(keptIDs).count == keptIDs.count,
              lines.allSatisfy({ l in
                  guard let e = l.keeping else { return true }
                  return l.rounds == e.rounds && l.caliber.id == e.caliber?.id && allEntries.contains { $0.id == e.id }
              }) else { throw InventoryError.invalidRounds }
        // Nothing about what was shot changed (e.g. only the date or location): keep the draws as they are.
        let unchanged = allEntries.count == lines.count && zip(allEntries, lines).allSatisfy { e, l in
            e.firearm?.id == l.firearm?.id && e.caliber?.id == l.caliber.id && e.rounds == l.rounds
                && (l.lot == nil || e.chosenLot?.id == l.lot?.id)
        }
        if unchanged && trip.modelContext != nil {
            try context.save()
            return
        }

        // Kept rows aren't touched: only the others go back into stock and are drawn again.
        let oldEntries = allEntries.filter { !keptIDs.contains($0.id) }
        let keptEntries = allEntries.filter { keptIDs.contains($0.id) }
        let drawnLines = lines.filter { $0.keeping == nil }
        let oldDraws = oldEntries.flatMap { $0.draws ?? [] }
        let liveDraws = oldDraws.filter { $0.lot != nil }
        // Draws whose purchase was deleted can't be put back; keep them per caliber.
        var orphans: [UUID: [LotDraw]] = [:]
        for entry in oldEntries {
            guard let cid = entry.caliber?.id else { continue }
            orphans[cid, default: []] += (entry.draws ?? []).filter { $0.lot == nil }
        }
        Inventory.revert(liveDraws)

        // Chosen ammo: each purchase must have enough for every line that uses it.
        var perLot: [UUID: (lot: AmmoLot, rounds: Int)] = [:]
        var chosenPerCaliber: [UUID: Int] = [:]
        for line in drawnLines {
            guard let lot = line.lot else { continue }
            perLot[lot.id, default: (lot, 0)].rounds += line.rounds
            chosenPerCaliber[line.caliber.id, default: 0] += line.rounds
        }
        for (_, request) in perLot where request.rounds > request.lot.quantityRemaining {
            Inventory.reapply(liveDraws)
            let name = request.lot.product.isEmpty ? (request.lot.caliber?.name ?? "ammo") : request.lot.product
            throw InventoryError.insufficientRounds(caliber: name, available: request.lot.quantityRemaining, requested: request.rounds)
        }
        // Everything else: oldest first, per caliber (lines sharing a caliber count together).
        var requested: [UUID: (caliber: Caliber, rounds: Int)] = [:]
        for line in drawnLines where line.lot == nil {
            requested[line.caliber.id, default: (line.caliber, 0)].rounds += line.rounds
        }
        for (id, request) in requested {
            let kept = (orphans[id] ?? []).reduce(0) { $0 + $1.rounds }
            let needed = max(request.rounds - kept, 0)
            let available = Inventory.availableRounds(in: request.caliber.lots ?? []) - chosenPerCaliber[id, default: 0]
            if needed > available {
                Inventory.reapply(liveDraws)
                throw InventoryError.insufficientRounds(caliber: request.caliber.name, available: available + kept, requested: request.rounds)
            }
        }

        // From here on everything is applied together: any failure undoes all of it.
        do {
            if trip.modelContext == nil { context.insert(trip) }
            // Detach the orphan draws so deleting the old entries doesn't delete them.
            for draws in orphans.values { for d in draws { d.entry = nil } }
            trip.entries = keptEntries
            for entry in oldEntries { context.delete(entry) }

            var oldestFirst: [(entry: RangeTripEntry, line: TripLine)] = []
            let now = Date.now
            for (position, line) in lines.enumerated() {
                // Rows are listed by when they were created: keep them in the order given.
                let created = now.addingTimeInterval(Double(position) / 100)
                if let kept = line.keeping {
                    kept.firearm = line.firearm
                    kept.createdAt = created
                    continue
                }
                let entry = RangeTripEntry()
                entry.createdAt = created
                entry.firearm = line.firearm
                entry.caliber = line.caliber
                entry.rounds = line.rounds
                context.insert(entry)
                entry.trip = trip
                if let lot = line.lot {
                    for draw in try Inventory.draw(line.rounds, caliberName: lot.product, from: [lot]) {
                        context.insert(draw)
                        draw.entry = entry
                    }
                } else {
                    oldestFirst.append((entry, line))
                }
            }
            for (entry, line) in oldestFirst {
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
        } catch {
            context.rollback() // never leave a half-applied trip behind
            throw error
        }
    }

    /// Deletes the trip and puts its rounds back into the lots they came from.
    public static func delete(_ trip: RangeTrip, in context: ModelContext) throws {
        Inventory.revert((trip.entries ?? []).flatMap { $0.draws ?? [] })
        context.delete(trip)
        try context.save()
    }
}
