import Foundation

// Plain Codable copies of every model. Relationships are stored as ids; Decimals as exact strings.

struct ExactDecimal: Codable, Equatable {
    var value: Decimal
    init(_ value: Decimal) { self.value = value }
    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let v = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
            throw BackupError.corrupt("Bad number “\(text)”")
        }
        value = v
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(NSDecimalNumber(decimal: value).description(withLocale: Locale(identifier: "en_US_POSIX")))
    }
}

struct TaxComponentDTO: Codable {
    var label: String
    var rate: ExactDecimal
    init(_ c: TaxComponent) { label = c.label; rate = .init(c.rate) }
    var model: TaxComponent { TaxComponent(label: label, rate: rate.value) }
}

struct TaxLineDTO: Codable {
    var label: String
    var rate: ExactDecimal
    var amount: ExactDecimal
}

struct CostDTO: Codable {
    var shelfPrice: ExactDecimal
    var currency: String
    var exchangeRate: ExactDecimal
    var subtotal: ExactDecimal
    var taxLines: [TaxLineDTO]
    var total: ExactDecimal

    init(_ c: CostBreakdown) {
        shelfPrice = .init(c.shelfPrice); currency = c.currency; exchangeRate = .init(c.exchangeRate)
        subtotal = .init(c.subtotal); total = .init(c.total)
        taxLines = c.taxLines.map { TaxLineDTO(label: $0.label, rate: .init($0.rate), amount: .init($0.amount)) }
    }
    var model: CostBreakdown {
        CostBreakdown(shelfPrice: shelfPrice.value, currency: currency, exchangeRate: exchangeRate.value, subtotal: subtotal.value,
                      taxLines: taxLines.map { TaxLine(label: $0.label, rate: $0.rate.value, amount: $0.amount.value) }, total: total.value)
    }
}

struct CaliberDTO: Codable {
    var id: UUID; var createdAt: Date; var name: String; var colorIndex: Int; var targetRounds: Int
}

struct FirearmDTO: Codable {
    var id: UUID; var createdAt: Date; var make: String; var model: String; var nickname: String
    var typeRaw: String; var actionRaw: String; var caliberIDs: [UUID]; var serialNumber: String
    var classificationRaw: String; var barrelLength: String; var condition: String; var storageLocation: String
    var yearMade: Int?
    var acquiredDate: Date?; var acquiredFrom: String; var cost: CostDTO?; var estimatedValue: ExactDecimal?
    var valueUpdatedAt: Date?; var statusRaw: String; var soldDate: Date?; var soldPrice: ExactDecimal?; var notes: String
}

struct AmmoLotDTO: Codable {
    var id: UUID; var createdAt: Date; var caliberID: UUID?; var product: String; var bulletWeight: String
    var ammoTypeRaw: String; var quantityPurchased: Int; var quantityRemaining: Int; var roundsPerBox: Int
    var purchaseDate: Date; var store: String; var cost: CostDTO?; var notes: String
}

struct GearDTO: Codable {
    var id: UUID; var createdAt: Date; var name: String; var category: String; var firearmID: UUID?
    var purchaseDate: Date; var store: String; var cost: CostDTO?; var notes: String
    // Added in 1.0.2; missing in older backups.
    var estimatedValue: ExactDecimal?; var valueUpdatedAt: Date?
    // Added in 1.0.5.
    var quantity: Int?; var capacity: Int?; var includedWithFirearm: Bool?
}

struct TripDTO: Codable {
    var id: UUID; var createdAt: Date; var date: Date; var location: String; var notes: String
}

struct TripEntryDTO: Codable {
    var id: UUID; var createdAt: Date; var tripID: UUID?; var firearmID: UUID?; var caliberID: UUID?; var rounds: Int
}

struct LotDrawDTO: Codable {
    var id: UUID; var createdAt: Date; var lotID: UUID?; var entryID: UUID?; var rounds: Int; var costPerRoundAtTime: ExactDecimal
}

struct AdjustmentDTO: Codable {
    var id: UUID; var createdAt: Date; var lotID: UUID?; var delta: Int; var reason: String; var date: Date
}

struct WishlistDTO: Codable {
    var id: UUID; var createdAt: Date; var name: String; var kindRaw: String; var price: ExactDecimal
    var currency: String; var exchangeRate: ExactDecimal; var taxPresetID: UUID?; var quantity: Int; var url: String; var notes: String
}

struct TaxPresetDTO: Codable {
    var id: UUID; var createdAt: Date; var name: String; var components: [TaxComponentDTO]; var isBuiltIn: Bool; var sortOrder: Int
}

struct AttachmentDTO: Codable {
    enum Owner: String, Codable { case firearm, lot, gear }
    var id: UUID; var createdAt: Date; var kindRaw: String; var filename: String; var addedAt: Date
    var owner: Owner?; var ownerID: UUID?
    var sortOrder: Int? // Added in 1.0.8.
    /// Path inside the archive, e.g. "attachments/<uuid>". Nil when the attachment had no data.
    var file: String?
}

struct BackupPayload: Codable {
    var calibers: [CaliberDTO] = []
    var firearms: [FirearmDTO] = []
    var lots: [AmmoLotDTO] = []
    var gear: [GearDTO] = []
    var trips: [TripDTO] = []
    var tripEntries: [TripEntryDTO] = []
    var lotDraws: [LotDrawDTO] = []
    var adjustments: [AdjustmentDTO] = []
    var wishlist: [WishlistDTO] = []
    var taxPresets: [TaxPresetDTO] = []
    var attachments: [AttachmentDTO] = []

    var counts: [String: Int] {
        ["firearms": firearms.count, "calibers": calibers.count, "lots": lots.count, "gear": gear.count,
         "trips": trips.count, "wishlist": wishlist.count, "taxPresets": taxPresets.count, "attachments": attachments.count]
    }
}
