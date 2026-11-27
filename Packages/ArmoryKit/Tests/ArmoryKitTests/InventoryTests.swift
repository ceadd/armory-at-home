import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

private func date(_ s: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f.date(from: s)!
}

@MainActor private func lot(_ ctx: ModelContext, _ day: String, _ remaining: Int, total: Decimal = 10) -> AmmoLot {
    let l = AmmoLot()
    l.purchaseDate = date(day)
    l.quantityPurchased = remaining
    l.quantityRemaining = remaining
    l.cost = .plain(total, currency: "CAD")
    ctx.insert(l)
    return l
}

@MainActor private struct NineFixture {
    let ctx: ModelContext
    let nine: Caliber
    let nineLot: AmmoLot
    let gun: Firearm
    let gun2: Firearm
    let trip: RangeTrip

    init() throws {
        ctx = try makeTestContext()
        nine = Caliber()
        nine.name = "9mm"
        ctx.insert(nine)
        nineLot = AmmoLot()
        nineLot.caliber = nine
        nineLot.quantityPurchased = 180
        nineLot.quantityRemaining = 180
        nineLot.cost = .plain(d("68.40"), currency: "CAD") // $0.38 a round
        ctx.insert(nineLot)
        gun = Firearm()
        gun.make = "Beretta"
        gun.calibers = [nine]
        ctx.insert(gun)
        gun2 = Firearm()
        gun2.make = "Other"
        gun2.calibers = [nine]
        ctx.insert(gun2)
        trip = RangeTrip()
        ctx.insert(trip)
        try ctx.save()
    }
}

@MainActor @Test func drawsOldestFirst() throws {
    let ctx = try makeTestContext()
    let a = lot(ctx, "2026-01-10", 100), b = lot(ctx, "2026-03-01", 50), c = lot(ctx, "2026-02-01", 30)
    let draws = try Inventory.draw(120, caliberName: ".22 LR", from: [b, a, c])
    #expect(draws.map(\.rounds) == [100, 20])
    #expect(draws[0].lot === a)
    #expect(draws[1].lot === c)
    #expect(Array<Int>([a.quantityRemaining, c.quantityRemaining, b.quantityRemaining]) == Array<Int>([0, 10, 50]))
    #expect(draws[0].costPerRoundAtTime == d("0.1"))
}

@MainActor @Test func insufficientChangesNothing() throws {
    let ctx = try makeTestContext()
    let a = lot(ctx, "2026-01-10", 100), b = lot(ctx, "2026-02-10", 80)
    #expect(throws: InventoryError.insufficientRounds(caliber: "9mm", available: 180, requested: 200)) {
        try Inventory.draw(200, caliberName: "9mm", from: [a, b])
    }
    #expect(Array<Int>([a.quantityRemaining, b.quantityRemaining]) == Array<Int>([100, 80]))
}

@MainActor @Test func zeroOrNegativeRoundsRejected() {
    #expect(throws: InventoryError.invalidRounds) { try Inventory.draw(0, caliberName: "x", from: []) }
    #expect(throws: InventoryError.invalidRounds) { try Inventory.draw(-5, caliberName: "x", from: []) }
}

@MainActor @Test func revertPutsRoundsBack() throws {
    let ctx = try makeTestContext()
    let a = lot(ctx, "2026-01-10", 100), b = lot(ctx, "2026-02-10", 80)
    let draws = try Inventory.draw(150, caliberName: "9mm", from: [a, b])
    Inventory.revert(draws)
    #expect(Array<Int>([a.quantityRemaining, b.quantityRemaining]) == Array<Int>([100, 80]))
}

@MainActor @Test func editAndDeleteTripRestoresStock() throws {
    let f = try NineFixture()
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 150)], in: f.ctx)
    #expect(f.nine.roundsOnHand == 30)
    #expect(f.trip.ammoCost == d("57.00"))
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 100)], in: f.ctx)
    #expect(f.nine.roundsOnHand == 80)
    #expect(f.trip.totalRounds == 100)
    #expect(f.gun.roundsFired == 100)
    try RangeTripEditor.delete(f.trip, in: f.ctx)
    #expect(f.nine.roundsOnHand == 180)
    #expect(try f.ctx.fetchCount(FetchDescriptor<LotDraw>()) == 0)
}

@MainActor @Test func failedEditKeepsPreviousTrip() throws {
    let f = try NineFixture()
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 150)], in: f.ctx)
    #expect(throws: InventoryError.self) {
        try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 500)], in: f.ctx)
    }
    #expect(f.nine.roundsOnHand == 30)
    #expect(f.trip.totalRounds == 150)
    #expect(f.trip.ammoCost == d("57.00"))
}

@MainActor @Test func twoLinesSameCaliberCountTogether() throws {
    let f = try NineFixture()
    #expect(throws: InventoryError.insufficientRounds(caliber: "9mm", available: 180, requested: 200)) {
        try RangeTripEditor.save(f.trip, lines: [
            TripLine(firearm: f.gun, caliber: f.nine, rounds: 100),
            TripLine(firearm: f.gun2, caliber: f.nine, rounds: 100),
        ], in: f.ctx)
    }
    #expect(f.nine.roundsOnHand == 180)
    #expect(f.trip.totalRounds == 0)
}

@MainActor @Test func deletingLotKeepsTripCost() throws {
    let f = try NineFixture()
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 150)], in: f.ctx)
    f.ctx.delete(f.nineLot)
    try f.ctx.save()
    #expect(f.trip.totalRounds == 150)
    #expect(f.trip.ammoCost == d("57.00"))
}

@MainActor @Test func failedNewTripIsNotInserted() throws {
    let f = try NineFixture()
    let fresh = RangeTrip()
    #expect(throws: InventoryError.self) {
        try RangeTripEditor.save(fresh, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 999)], in: f.ctx)
    }
    try f.ctx.save()
    #expect(try f.ctx.fetchCount(FetchDescriptor<RangeTrip>()) == 1) // only the fixture's trip
}

@MainActor @Test func editAfterLotDeletedKeepsHistory() throws {
    let f = try NineFixture()
    let other = AmmoLot()
    other.caliber = f.nine
    other.purchaseDate = Date.distantFuture
    other.quantityPurchased = 500
    other.quantityRemaining = 500
    other.cost = .plain(100, currency: "CAD") // $0.20 a round
    f.ctx.insert(other)
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 150)], in: f.ctx)
    #expect(other.quantityRemaining == 500) // drawn from the older nineLot
    f.ctx.delete(f.nineLot)
    try f.ctx.save()
    // Saving the same lines again (e.g. only the location changed) must not redraw.
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 150)], in: f.ctx)
    #expect(other.quantityRemaining == 500)
    #expect(f.trip.ammoCost == d("57.00"))
    // Adding 20 rounds draws only the difference from live stock.
    try RangeTripEditor.save(f.trip, lines: [TripLine(firearm: f.gun, caliber: f.nine, rounds: 170)], in: f.ctx)
    #expect(other.quantityRemaining == 480)
    #expect(f.trip.ammoCost == d("61.00"))
}
