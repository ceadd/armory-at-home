import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

@MainActor @Test func magazinePricePerMagazine() throws {
    let ctx = try makeTestContext()
    let bought = GearItem(); bought.name = "Spare mags"; bought.category = "Magazines"; bought.quantity = 3; bought.capacity = 15
    bought.cost = .plain(d("134.97"), currency: "CAD"); ctx.insert(bought)
    #expect(bought.isMagazine)
    #expect(bought.pricePerItem == d("44.99"))
    #expect(bought.currentValue == d("134.97"))

    let included = GearItem(); included.name = "Factory mags"; included.category = "magazines"; included.quantity = 2
    included.includedWithFirearm = true; ctx.insert(included)
    #expect(included.isMagazine)
    #expect(included.pricePerItem == nil)          // came with the gun: no separate price
    #expect(included.currentValue == 0)
    #expect(included.paidTotal == 0)
}

@MainActor @Test func includedMagazinesAreNotPurchases() throws {
    let ctx = try makeTestContext()
    let included = GearItem(); included.name = "Factory mags"; included.category = "Magazines"; included.includedWithFirearm = true
    included.cost = .plain(50, currency: "CAD") // ignored: it came with the firearm
    ctx.insert(included)
    let spare = GearItem(); spare.name = "Spare"; spare.category = "Magazines"; spare.cost = .plain(40, currency: "CAD"); ctx.insert(spare)
    let entries = PurchaseLedger.entries(firearms: [], lots: [], gear: [included, spare])
    #expect(entries.map(\.title) == ["Spare"])
    let s = OverviewStats.compute(firearms: [], calibers: [], gear: [included, spare], now: .now)
    #expect(s.gearPaid == 40)
    #expect(s.gearValue == 40)
}

@MainActor @Test func firearmYearMade() throws {
    let g = Firearm()
    #expect(g.yearMade == nil)
    g.yearMade = 1944
    #expect(g.yearMade == 1944)
}

@MainActor @Test func yearAndMagazineFieldsSurviveBackup() throws {
    let src = try makeTestContext()
    let g = Firearm(); g.make = "Lee-Enfield"; g.yearMade = 1944; src.insert(g)
    let m = GearItem(); m.name = "Stripper clips"; m.category = "Magazines"; m.quantity = 5; m.capacity = 5; m.includedWithFirearm = true
    src.insert(m); m.firearm = g
    try src.save()
    let file = FileManager.default.temporaryDirectory.appending(path: "mag-\(UUID().uuidString).armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.5", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.5",
                                  safetyBackupDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let back = try #require(try dst.fetch(FetchDescriptor<GearItem>()).first)
    #expect(back.quantity == 5)
    #expect(back.capacity == 5)
    #expect(back.includedWithFirearm)
    #expect(back.firearm?.yearMade == 1944)
}
