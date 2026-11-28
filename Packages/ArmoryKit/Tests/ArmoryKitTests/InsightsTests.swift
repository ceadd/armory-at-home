import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

private let now = ISO8601DateFormatter().date(from: "2026-11-27T12:00:00Z")!
private func daysAgo(_ n: Double) -> Date { now.addingTimeInterval(-n * 86400) }
private func day(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }

@MainActor private func firearm(_ ctx: ModelContext, _ make: String, paid: Decimal, estimate: Decimal?, updated: Date? = nil, document: Bool = false, sold: Bool = false) -> Firearm {
    let g = Firearm()
    g.make = make
    g.model = "Test"
    g.cost = .plain(paid, currency: "CAD")
    g.estimatedValue = estimate
    g.valueUpdatedAt = updated ?? (estimate == nil ? nil : now)
    if document {
        let doc = FileAttachment()
        doc.kind = .document
        g.attachments = [doc]
    }
    if sold { g.status = .sold }
    ctx.insert(g)
    return g
}

@MainActor private func caliber(_ ctx: ModelContext, _ name: String, target: Int, rounds: Int, total: Decimal) -> Caliber {
    let c = Caliber()
    c.name = name
    c.targetRounds = target
    ctx.insert(c)
    let l = AmmoLot()
    l.caliber = c
    l.quantityPurchased = rounds
    l.quantityRemaining = rounds
    l.cost = .plain(total, currency: "CAD")
    ctx.insert(l)
    return c
}

@MainActor @Test func collectionValueFallsBackToPaid() throws {
    let ctx = try makeTestContext()
    let a = firearm(ctx, "Alpha", paid: 1000, estimate: 900, updated: daysAgo(400), document: true)
    let b = firearm(ctx, "Bravo", paid: 500, estimate: nil)
    let c = firearm(ctx, "Charlie", paid: 300, estimate: 300, document: true, sold: true)
    let s = OverviewStats.compute(firearms: [a, b, c], calibers: [], now: now)
    #expect(s.collectionValue == 1400)
    #expect(s.paidTotal == 1500)
    #expect(s.firearmCount == 2)
    #expect(s.classificationCounts[.nonRestricted] == 2)
    #expect(s.attention == [
        .missingEstimate(firearmID: b.id, name: b.displayName),
        .staleValue(firearmID: a.id, name: a.displayName, updated: daysAgo(400)),
        .missingReceipt(firearmID: b.id, name: b.displayName),
    ])
}

@MainActor @Test func caliberSummaries() throws {
    let ctx = try makeTestContext()
    let nine = caliber(ctx, "9mm", target: 500, rounds: 180, total: d("68.40"))
    let ttwo = caliber(ctx, ".22 LR", target: 0, rounds: 1850, total: d("203.50"))
    let g = Firearm()
    g.make = "Beretta"
    g.model = "92FS"
    g.calibers = [nine]
    ctx.insert(g)
    let s = OverviewStats.compute(firearms: [g], calibers: [nine, ttwo], now: now)
    #expect(s.calibers.map(\.status) == [.noTarget, .belowTarget])
    #expect(s.calibers.map(\.name) == [".22 LR", "9mm"])
    #expect(s.calibers[1].firearmNames == ["Beretta 92FS"])
    #expect(s.calibers[1].averageCostPerRound == d("0.38"))
    #expect(s.calibers[1].fillFraction == 0.36)
    #expect(s.roundsOnHand == 2030)
    #expect(s.ammoValue == d("271.90"))
    #expect(s.averageCostPerRound == d("271.90") / 2030)
    #expect(s.attention.first == .belowTarget(caliberID: nine.id, name: "9mm", rounds: 180, target: 500))
}

@MainActor @Test func stockedWhenAtTarget() throws {
    let ctx = try makeTestContext()
    let c = caliber(ctx, "12 GA", target: 100, rounds: 150, total: 50)
    let s = OverviewStats.compute(firearms: [], calibers: [c], now: now)
    #expect(s.calibers[0].status == .stocked)
    #expect(s.calibers[0].fillFraction == 1)
    #expect(s.attention.isEmpty)
}

@MainActor @Test func emptyLibrary() {
    let s = OverviewStats.compute(firearms: [], calibers: [], now: now)
    #expect(s.collectionValue == 0)
    #expect(s.averageCostPerRound == 0)
    #expect(s.attention.isEmpty)
    #expect(s.calibers.isEmpty)
}

@MainActor @Test func ledgerTotalsByKindAndYear() throws {
    let ctx = try makeTestContext()
    let gun2025 = Firearm(); gun2025.make = "Old"; gun2025.acquiredDate = day("2025-06-01"); gun2025.cost = .plain(400, currency: "CAD"); ctx.insert(gun2025)
    let gun2026 = Firearm(); gun2026.make = "New"; gun2026.acquiredDate = day("2026-03-01"); gun2026.cost = .plain(1000, currency: "CAD"); ctx.insert(gun2026)
    let lot2026 = AmmoLot(); lot2026.purchaseDate = day("2026-05-01"); lot2026.product = "FMJ"; lot2026.quantityPurchased = 200
    lot2026.cost = try TaxCalculator.breakdown(shelfPrice: d("79.96"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: bcTaxes)
    ctx.insert(lot2026)
    let scope2026 = GearItem(); scope2026.name = "Scope"; scope2026.purchaseDate = day("2026-07-01"); scope2026.cost = .plain(200, currency: "CAD"); ctx.insert(scope2026)
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!

    let e = PurchaseLedger.entries(firearms: [gun2025, gun2026], lots: [lot2026], gear: [scope2026])
    #expect(e.count == 4)
    #expect(e.map(\.date) == e.map(\.date).sorted(by: >))
    #expect(PurchaseLedger.totals(e, kind: nil, year: 2026, calendar: cal).spent == d("1289.56"))
    #expect(PurchaseLedger.totals(e, kind: .ammo, year: nil, calendar: cal).tax == d("9.60"))
    #expect(PurchaseLedger.totals(e, kind: .firearm, year: nil, calendar: cal).spent == 1400)
}

@MainActor @Test func activityNewestFirstAndLimited() throws {
    let ctx = try makeTestContext()
    let gun = Firearm(); gun.make = "Tikka"; gun.createdAt = daysAgo(30); ctx.insert(gun)
    let c = Caliber(); c.name = "9mm"; ctx.insert(c)
    let lot = AmmoLot(); lot.caliber = c; lot.quantityPurchased = 500; lot.purchaseDate = daysAgo(10); ctx.insert(lot)
    let trip = RangeTrip(); trip.date = daysAgo(2); ctx.insert(trip)
    let entry = RangeTripEntry(); entry.caliber = c; entry.rounds = 150; ctx.insert(entry); entry.trip = trip
    let items = ActivityFeed.recent(firearms: [gun], lots: [lot], trips: [trip], adjustments: [], limit: 2)
    #expect(items.count == 2)
    #expect(items[0].date >= items[1].date)
    #expect(items[0].roundsDelta == -150)
    #expect(items[0].title == "Range trip · 9mm")
    #expect(items[1].roundsDelta == 500)
    #expect(items[1].title == "Purchased 9mm · 500 rds")
}

@MainActor @Test func gearAndTotalValue() throws {
    let ctx = try makeTestContext()
    let gun = firearm(ctx, "Alpha", paid: 1000, estimate: 900, document: true)
    let nine = caliber(ctx, "9mm", target: 0, rounds: 180, total: d("68.40"))
    let scope = GearItem(); scope.name = "Scope"; scope.cost = .plain(600, currency: "CAD"); ctx.insert(scope)       // no estimate → paid
    let dot = GearItem(); dot.name = "Red dot"; dot.cost = .plain(300, currency: "CAD"); dot.estimatedValue = 250; ctx.insert(dot)
    let s = OverviewStats.compute(firearms: [gun], calibers: [nine], gear: [scope, dot], now: now)
    #expect(s.collectionValue == 900)
    #expect(s.gearValue == 850)
    #expect(s.gearPaid == 900)
    #expect(s.gearCount == 2)
    #expect(s.ammoValue == d("68.40"))
    #expect(s.totalValue == d("1818.40"))
}

@MainActor @Test func activityIncludesGear() throws {
    let ctx = try makeTestContext()
    let scope = GearItem(); scope.name = "Scope"; scope.purchaseDate = daysAgo(1); ctx.insert(scope)
    let items = ActivityFeed.recent(firearms: [], lots: [], trips: [], adjustments: [], gear: [scope], limit: 5)
    #expect(items.map(\.title) == ["Bought Scope"])
}
