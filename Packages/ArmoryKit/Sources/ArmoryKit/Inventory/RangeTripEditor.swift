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
    /// If stock is short for any caliber, nothing changes and the error is thrown.
    public static func save(_ trip: RangeTrip, lines: [TripLine], in context: ModelContext) throws {
        if lines.contains(where: { $0.rounds <= 0 }) { throw InventoryError.invalidRounds }

        let oldEntries = trip.entries ?? []
        let oldDraws = oldEntries.flatMap { $0.draws ?? [] }
        Inventory.revert(oldDraws)

        // Check every caliber against stock (lines sharing a caliber count together).
        var requested: [UUID: (caliber: Caliber, rounds: Int)] = [:]
        for line in lines {
            requested[line.caliber.id, default: (line.caliber, 0)].rounds += line.rounds
        }
        for (_, request) in requested {
            let available = Inventory.availableRounds(in: request.caliber.lots ?? [])
            if request.rounds > available {
                Inventory.reapply(oldDraws)
                throw InventoryError.insufficientRounds(caliber: request.caliber.name, available: available, requested: request.rounds)
            }
        }

        if trip.modelContext == nil { context.insert(trip) }
        trip.entries = []
        for entry in oldEntries { context.delete(entry) }

        for line in lines {
            let entry = RangeTripEntry()
            entry.firearm = line.firearm
            entry.caliber = line.caliber
            entry.rounds = line.rounds
            context.insert(entry)
            entry.trip = trip
            let draws = try Inventory.draw(line.rounds, caliberName: line.caliber.name, from: line.caliber.lots ?? [])
            for draw in draws {
                context.insert(draw)
                draw.entry = entry
            }
        }
        try context.save()
    }

    /// Deletes the trip and puts its rounds back into the lots they came from.
    public static func delete(_ trip: RangeTrip, in context: ModelContext) throws {
        Inventory.revert((trip.entries ?? []).flatMap { $0.draws ?? [] })
        context.delete(trip)
        try context.save()
    }
}
