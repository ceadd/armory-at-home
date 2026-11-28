import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

let bcTaxes = [TaxComponent(label: "GST", rate: d("0.05")), TaxComponent(label: "PST", rate: d("0.07"))]

@MainActor @Test func lotCostMath() throws {
    let ctx = try makeTestContext()
    let lot = AmmoLot()
    lot.quantityPurchased = 200
    lot.quantityRemaining = 150
    lot.cost = try TaxCalculator.breakdown(shelfPrice: d("79.96"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: bcTaxes)
    ctx.insert(lot)
    #expect(lot.costPerRound == d("0.4478"))
    #expect(lot.remainingValue == d("67.17"))
    #expect(lot.roundsUsed == 50)
}

@MainActor @Test func lotWithNoQuantityHasZeroCostPerRound() {
    let lot = AmmoLot()
    lot.cost = .plain(10, currency: "CAD")
    #expect(lot.costPerRound == 0)
    #expect(lot.remainingValue == 0)
}

@MainActor @Test func setQuantityPurchasedRejectsBelowUsed() throws {
    let lot = AmmoLot()
    lot.quantityPurchased = 100
    lot.quantityRemaining = 40 // 60 used
    #expect(throws: ModelError.quantityBelowUsed(used: 60)) { try lot.setQuantityPurchased(50) }
    #expect(lot.quantityPurchased == 100)
    try lot.setQuantityPurchased(120)
    #expect(lot.quantityRemaining == 60)
    #expect(lot.quantityPurchased == 120)
}

@MainActor @Test func caliberRoundsAndFirearmLink() throws {
    let ctx = try makeTestContext()
    let nine = Caliber()
    nine.name = "9mm"
    ctx.insert(nine)
    for n in [100, 80] {
        let l = AmmoLot()
        l.caliber = nine
        l.quantityPurchased = n
        l.quantityRemaining = n
        ctx.insert(l)
    }
    let g = Firearm()
    g.make = "Beretta"
    g.model = "92FS"
    g.calibers = [nine]
    ctx.insert(g)
    try ctx.save()
    #expect(nine.roundsOnHand == 180)
    #expect(nine.firearms?.count == 1)
    #expect(g.displayName == "Beretta 92FS")
    g.nickname = "Duty pistol"
    #expect(g.displayName == "Duty pistol")
}

@MainActor @Test func enumsRoundTripThroughRawStorage() {
    let g = Firearm()
    g.type = .shotgun
    g.action = .pump
    g.classification = .restricted
    g.status = .sold
    #expect(g.typeRaw == "shotgun")
    #expect(g.type == .shotgun)
    #expect(g.action == .pump)
    #expect(g.classification == .restricted)
    #expect(g.status == .sold)
}

@MainActor @Test func seedsTaxPresetsOnce() throws {
    let ctx = try makeTestContext()
    try ArmoryStore.seedTaxPresetsIfNeeded(ctx)
    try ArmoryStore.seedTaxPresetsIfNeeded(ctx)
    #expect(try ctx.fetchCount(FetchDescriptor<TaxPreset>()) == BuiltInTaxPresets.all.count)
}

@MainActor @Test func deletingFirearmCascadesAttachments() throws {
    let ctx = try makeTestContext()
    let g = Firearm()
    let a = FileAttachment()
    a.kind = .photo
    a.data = Data([1, 2, 3])
    g.attachments = [a]
    ctx.insert(g)
    try ctx.save()
    #expect(g.photos.count == 1)
    #expect(g.documents.isEmpty)
    ctx.delete(g)
    try ctx.save()
    #expect(try ctx.fetchCount(FetchDescriptor<FileAttachment>()) == 0)
}

@MainActor @Test func usedBeforeTrackingKeepsCostPerRound() throws {
    let ctx = try makeTestContext()
    let lot = AmmoLot()
    lot.product = "Old box"
    lot.quantityPurchased = 200
    lot.quantityRemaining = 200
    lot.cost = try TaxCalculator.breakdown(shelfPrice: d("79.96"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: bcTaxes)
    ctx.insert(lot)
    try lot.markUsedBeforeTracking(remaining: 120, in: ctx)
    #expect(lot.quantityRemaining == 120)
    #expect(lot.roundsUsed == 80)
    #expect(lot.costPerRound == d("0.4478"))       // still the whole purchase ÷ 200
    #expect(lot.remainingValue == d("53.74"))       // 120 × 0.4478
    #expect(lot.adjustments?.count == 1)
    #expect(lot.adjustments?.first?.delta == -80)
    #expect(lot.adjustments?.first?.reason == AmmoLot.usedBeforeTrackingReason)
}

@MainActor @Test func usedBeforeTrackingRejectsBadCounts() throws {
    let ctx = try makeTestContext()
    let lot = AmmoLot()
    lot.quantityPurchased = 100
    lot.quantityRemaining = 100
    ctx.insert(lot)
    #expect(throws: ModelError.invalidRemaining(max: 100)) { try lot.markUsedBeforeTracking(remaining: 150, in: ctx) }
    #expect(throws: ModelError.invalidRemaining(max: 100)) { try lot.markUsedBeforeTracking(remaining: -1, in: ctx) }
    try lot.markUsedBeforeTracking(remaining: 100, in: ctx) // nothing used: no adjustment
    #expect((lot.adjustments ?? []).isEmpty)
    #expect(lot.quantityRemaining == 100)
}

@Test func ammoTypesIncludeLead() {
    #expect(AmmoType.allCases.map(\.displayName).contains("Lead"))
    #expect(AmmoType(rawValue: "lead")?.displayName == "Lead")
    #expect(AmmoType(rawValue: "copperPlated")?.displayName == "Copper plated")
    #expect(AmmoType(rawValue: "polymerTip")?.displayName == "Polymer tip")
    #expect(AmmoType(rawValue: "softPoint") == .softPoint) // existing stored values still read
}
