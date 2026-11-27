import Foundation

public enum InventoryError: Error, Equatable {
    case insufficientRounds(caliber: String, available: Int, requested: Int)
    case invalidRounds
}

public enum Inventory {
    public static func availableRounds(in lots: [AmmoLot]) -> Int {
        lots.reduce(0) { $0 + max($1.quantityRemaining, 0) }
    }

    /// Oldest purchase first; ties broken by when the lot was entered.
    public static func orderedForUse(_ lots: [AmmoLot]) -> [AmmoLot] {
        lots.sorted { ($0.purchaseDate, $0.createdAt) < ($1.purchaseDate, $1.createdAt) }
    }

    /// Takes rounds from the oldest lots first. Checks stock before changing anything.
    /// The returned draws are not inserted into any context.
    public static func draw(_ rounds: Int, caliberName: String, from lots: [AmmoLot]) throws -> [LotDraw] {
        guard rounds > 0 else { throw InventoryError.invalidRounds }
        let available = availableRounds(in: lots)
        guard rounds <= available else {
            throw InventoryError.insufficientRounds(caliber: caliberName, available: available, requested: rounds)
        }
        var needed = rounds
        var draws: [LotDraw] = []
        for lot in orderedForUse(lots) where needed > 0 && lot.quantityRemaining > 0 {
            let take = min(needed, lot.quantityRemaining)
            let draw = LotDraw()
            draw.rounds = take
            draw.costPerRoundAtTime = lot.costPerRound
            draw.lot = lot
            lot.quantityRemaining -= take
            needed -= take
            draws.append(draw)
        }
        return draws
    }

    /// Puts drawn rounds back into the lots they came from.
    public static func revert(_ draws: [LotDraw]) {
        for draw in draws { draw.lot?.quantityRemaining += draw.rounds }
    }

    /// Undoes `revert` (used when an edit fails and the old trip must stand).
    static func reapply(_ draws: [LotDraw]) {
        for draw in draws { draw.lot?.quantityRemaining -= draw.rounds }
    }
}
