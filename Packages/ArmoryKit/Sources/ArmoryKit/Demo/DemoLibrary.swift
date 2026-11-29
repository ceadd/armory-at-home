import Foundation
import SwiftData

/// Made-up sample data used only for screenshots (launched with `-demo`, in memory).
@MainActor public enum DemoLibrary {
    public static func populate(_ context: ModelContext, now: Date) throws {
        let bc = BuiltInTaxPresets.all.first { $0.name.hasPrefix("British Columbia") }!.components
        func cost(_ shelf: String) -> CostBreakdown {
            try! TaxCalculator.breakdown(shelfPrice: Decimal(string: shelf)!, currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: bc)
        }
        func daysAgo(_ n: Double) -> Date { now.addingTimeInterval(-n * 86400) }

        // Calibers
        func caliber(_ name: String, _ target: Int, _ color: Int) -> Caliber {
            let c = Caliber(); c.name = name; c.targetRounds = target; c.colorIndex = color; c.createdAt = daysAgo(400)
            context.insert(c); return c
        }
        let lr22 = caliber(".22 LR", 1500, 0)
        let ga12 = caliber("12 GA", 150, 1)
        let x39 = caliber("7.62×39", 600, 2)
        let win308 = caliber(".308 Win", 100, 3)
        let brit303 = caliber(".303 British", 100, 4)
        let mm9 = caliber("9mm", 500, 5)

        // Firearms
        func firearm(_ make: String, _ model: String, _ type: FirearmType, _ action: FirearmAction, _ cal: Caliber,
                     shelf: String, value: String, acquired: Double, valueAge: Double = 30, serial: String,
                     restricted: Bool = false, receipt: Bool = true, barrel: String = "") -> Firearm {
            let g = Firearm()
            g.make = make; g.model = model; g.type = type; g.action = action; g.calibers = [cal]
            g.serialNumber = serial; g.classification = restricted ? .restricted : .nonRestricted
            g.acquiredDate = daysAgo(acquired); g.createdAt = daysAgo(acquired); g.acquiredFrom = "Local gun shop"
            g.cost = cost(shelf); g.estimatedValue = Decimal(string: value); g.valueUpdatedAt = daysAgo(valueAge)
            g.condition = "Very good"; g.storageLocation = "Safe A"; g.barrelLength = barrel
            context.insert(g)
            if receipt {
                let doc = FileAttachment(); doc.kind = .document; doc.filename = "Receipt.pdf"
                doc.setData(Data("%PDF-1.4\n% Demo receipt\n".utf8))
                context.insert(doc); doc.firearm = g
            }
            return g
        }
        let ruger = firearm("Ruger", "10/22 Carbine", .rifle, .semiAuto, lr22, shelf: "383.04", value: "400", acquired: 900, serial: "TX-48213", barrel: "18.5 in")
        _ = firearm("Remington", "870 Express", .shotgun, .pump, ga12, shelf: "490.18", value: "500", acquired: 700, serial: "RM-20577", receipt: false, barrel: "28 in")
        let tikka = firearm("Tikka", "T3x Lite", .rifle, .boltAction, win308, shelf: "1061.61", value: "1150", acquired: 28, serial: "TK-91046", barrel: "22.4 in")
        tikka.notes = "Leupold VX-3HD 3.5-10x40 mounted. Zeroed at 100 yd with 150 gr."
        let ranch = firearm("Ruger", "American Ranch", .rifle, .boltAction, x39, shelf: "713.39", value: "750", acquired: 320, serial: "RA-33190", barrel: "16.1 in")
        let enfield = firearm("Lee-Enfield", "No.4 Mk I", .rifle, .boltAction, brit303, shelf: "580.36", value: "900", acquired: 1100, valueAge: 425, serial: "LE-07731", barrel: "25.2 in")
        enfield.yearMade = 1944
        let beretta = firearm("Beretta", "92FS", .handgun, .semiAuto, mm9, shelf: "802.68", value: "850", acquired: 500, serial: "BR-55602", restricted: true, barrel: "4.9 in")
        _ = firearm("Browning", "Citori", .shotgun, .breakAction, ga12, shelf: "2141.96", value: "2200", acquired: 800, valueAge: 395, serial: "BC-16288", barrel: "30 in")

        // Ammo lots
        func lot(_ cal: Caliber, _ product: String, _ type: AmmoType, qty: Int, perBox: Int, shelf: String, bought: Double, weight: String = "") -> AmmoLot {
            let l = AmmoLot()
            l.caliber = cal; l.product = product; l.ammoType = type; l.bulletWeight = weight
            l.quantityPurchased = qty; l.quantityRemaining = qty; l.roundsPerBox = perBox
            l.purchaseDate = daysAgo(bought); l.createdAt = daysAgo(bought); l.store = "Local gun shop"; l.cost = cost(shelf)
            context.insert(l); return l
        }
        _ = lot(lr22, "Eley Club 40 gr", .lead, qty: 500, perBox: 50, shelf: "58.04", bought: 165, weight: "40 gr")
        _ = lot(lr22, "CCI Mini-Mag 40 gr", .copperPlated, qty: 350, perBox: 100, shelf: "40.63", bought: 86, weight: "40 gr")
        _ = lot(lr22, "Aguila Super Extra 40 gr", .lead, qty: 1000, perBox: 500, shelf: "80.36", bought: 9, weight: "40 gr")
        _ = lot(ga12, "Winchester AA 2¾″ #8 target", .birdshot, qty: 125, perBox: 25, shelf: "49.11", bought: 98)
        _ = lot(ga12, "Federal rifled slug 1 oz", .slug, qty: 25, perBox: 5, shelf: "31.25", bought: 54)
        _ = lot(ga12, "Remington 00 Buck 2¾″", .buckshot, qty: 25, perBox: 5, shelf: "25.89", bought: 54)
        _ = lot(x39, "Barnaul 123 gr FMJ", .fmj, qty: 560, perBox: 20, shelf: "240.00", bought: 141, weight: "123 gr")
        _ = lot(x39, "Hornady SST 123 gr", .softPoint, qty: 200, perBox: 20, shelf: "108.93", bought: 24, weight: "123 gr")
        _ = lot(win308, "Federal Fusion 150 gr", .softPoint, qty: 60, perBox: 20, shelf: "88.39", bought: 28, weight: "150 gr")
        _ = lot(win308, "PPU 150 gr FMJ", .fmj, qty: 60, perBox: 20, shelf: "66.96", bought: 28, weight: "150 gr")
        _ = lot(brit303, "PPU 174 gr FMJ", .fmj, qty: 60, perBox: 20, shelf: "101.79", bought: 210, weight: "174 gr")
        _ = lot(mm9, "Federal American Eagle 115 gr", .fmj, qty: 330, perBox: 50, shelf: "112.05", bought: 120, weight: "115 gr")
        try context.save()

        // Range trips (drawn oldest-lot-first, like real use)
        let trip1 = RangeTrip(); trip1.date = daysAgo(46); trip1.createdAt = daysAgo(46); trip1.location = "Valley Rod & Gun Club"
        try RangeTripEditor.save(trip1, lines: [TripLine(firearm: ranch, caliber: x39, rounds: 120)], in: context)
        let trip2 = RangeTrip(); trip2.date = daysAgo(5); trip2.createdAt = daysAgo(5); trip2.location = "Valley Rod & Gun Club"
        try RangeTripEditor.save(trip2, lines: [TripLine(firearm: beretta, caliber: mm9, rounds: 150)], in: context)

        // Gear
        let scope = GearItem(); scope.name = "Leupold VX-3HD 3.5-10x40"; scope.category = "Optics"; scope.firearm = tikka
        scope.purchaseDate = daysAgo(27); scope.createdAt = daysAgo(27); scope.store = "Local gun shop"; scope.cost = cost("649.99")
        scope.estimatedValue = 600; scope.valueUpdatedAt = daysAgo(27)
        context.insert(scope)
        func gear(_ name: String, _ category: String, _ firearm: Firearm, _ shelf: String, value: String? = nil, bought: Double) {
            let g = GearItem(); g.name = name; g.category = category; g.firearm = firearm
            g.purchaseDate = daysAgo(bought); g.createdAt = daysAgo(bought); g.store = "Local gun shop"; g.cost = cost(shelf)
            if let value { g.estimatedValue = Decimal(string: value); g.valueUpdatedAt = daysAgo(bought) }
            context.insert(g)
        }
        gear("Holosun HS403B red dot", "Red dot", ranch, "249.99", value: "220", bought: 300)
        gear("Spare Beretta magazines", "Magazines", beretta, "134.97", bought: 480)
        if let spare = try context.fetch(FetchDescriptor<GearItem>()).first(where: { $0.name == "Spare Beretta magazines" }) {
            spare.quantity = 3; spare.capacity = 15
        }
        let factory = GearItem(); factory.name = "Factory magazines"; factory.category = "Magazines"; factory.firearm = beretta
        factory.quantity = 2; factory.capacity = 15; factory.includedWithFirearm = true
        factory.purchaseDate = daysAgo(500); factory.createdAt = daysAgo(500)
        context.insert(factory)
        gear("Hogue rubber grip", "Grip", ruger, "39.99", bought: 850)

        // Wishlist
        let bcPresetID = try context.fetch(FetchDescriptor<TaxPreset>()).first { $0.name.hasPrefix("British Columbia") }?.id
        func wish(_ name: String, _ kind: WishlistKind, _ price: String, qty: Int = 1) {
            let w = WishlistItem(); w.name = name; w.kind = kind; w.price = Decimal(string: price)!; w.quantity = qty; w.currency = "CAD"
            w.taxPresetID = bcPresetID
            context.insert(w)
        }
        wish("9mm 115 gr FMJ, 500 rds", .ammo, "179.99")
        wish("Range bag", .gear, "89.99")
        wish(".303 stripper clips (10)", .gear, "24.99")
        try context.save()
    }
}
