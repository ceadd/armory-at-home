import Foundation
import SwiftData

public struct BackupManifest: Codable, Equatable, Sendable {
    public var formatVersion: Int
    public var appVersion: String
    public var createdAt: Date
    public var counts: [String: Int]

    public init(formatVersion: Int, appVersion: String, createdAt: Date, counts: [String: Int]) {
        self.formatVersion = formatVersion
        self.appVersion = appVersion
        self.createdAt = createdAt
        self.counts = counts
    }
}

public enum BackupError: Error, Equatable {
    case notABackup
    case newerFormat(found: Int, supported: Int)
    case corrupt(String)
}

@MainActor public enum BackupService {
    nonisolated public static let formatVersion = 1
    nonisolated public static let fileExtension = "armorybackup"

    // MARK: Export

    @discardableResult
    public static func export(from context: ModelContext, appVersion: String, to file: URL) throws -> BackupManifest {
        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        let attachmentsDir = work.appending(path: "attachments")
        try FileManager.default.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)

        var payload = BackupPayload()
        payload.calibers = try context.fetch(FetchDescriptor<Caliber>()).map {
            CaliberDTO(id: $0.id, createdAt: $0.createdAt, name: $0.name, colorIndex: $0.colorIndex, targetRounds: $0.targetRounds)
        }
        payload.firearms = try context.fetch(FetchDescriptor<Firearm>()).map { g in
            FirearmDTO(id: g.id, createdAt: g.createdAt, make: g.make, model: g.model, nickname: g.nickname,
                       typeRaw: g.typeRaw, actionRaw: g.actionRaw, caliberIDs: (g.calibers ?? []).map(\.id),
                       serialNumber: g.serialNumber, classificationRaw: g.classificationRaw, barrelLength: g.barrelLength,
                       condition: g.condition, storageLocation: g.storageLocation, acquiredDate: g.acquiredDate,
                       acquiredFrom: g.acquiredFrom, cost: g.cost.map(CostDTO.init), estimatedValue: g.estimatedValue.map(ExactDecimal.init),
                       valueUpdatedAt: g.valueUpdatedAt, statusRaw: g.statusRaw, soldDate: g.soldDate,
                       soldPrice: g.soldPrice.map(ExactDecimal.init), notes: g.notes)
        }
        payload.lots = try context.fetch(FetchDescriptor<AmmoLot>()).map { l in
            AmmoLotDTO(id: l.id, createdAt: l.createdAt, caliberID: l.caliber?.id, product: l.product, bulletWeight: l.bulletWeight,
                       ammoTypeRaw: l.ammoTypeRaw, quantityPurchased: l.quantityPurchased, quantityRemaining: l.quantityRemaining,
                       roundsPerBox: l.roundsPerBox, purchaseDate: l.purchaseDate, store: l.store, cost: l.cost.map(CostDTO.init), notes: l.notes)
        }
        payload.gear = try context.fetch(FetchDescriptor<GearItem>()).map { g in
            GearDTO(id: g.id, createdAt: g.createdAt, name: g.name, category: g.category, firearmID: g.firearm?.id,
                    purchaseDate: g.purchaseDate, store: g.store, cost: g.cost.map(CostDTO.init), notes: g.notes)
        }
        payload.trips = try context.fetch(FetchDescriptor<RangeTrip>()).map {
            TripDTO(id: $0.id, createdAt: $0.createdAt, date: $0.date, location: $0.location, notes: $0.notes)
        }
        payload.tripEntries = try context.fetch(FetchDescriptor<RangeTripEntry>()).map {
            TripEntryDTO(id: $0.id, createdAt: $0.createdAt, tripID: $0.trip?.id, firearmID: $0.firearm?.id, caliberID: $0.caliber?.id, rounds: $0.rounds)
        }
        payload.lotDraws = try context.fetch(FetchDescriptor<LotDraw>()).map {
            LotDrawDTO(id: $0.id, createdAt: $0.createdAt, lotID: $0.lot?.id, entryID: $0.entry?.id, rounds: $0.rounds,
                       costPerRoundAtTime: .init($0.costPerRoundAtTime))
        }
        payload.adjustments = try context.fetch(FetchDescriptor<StockAdjustment>()).map {
            AdjustmentDTO(id: $0.id, createdAt: $0.createdAt, lotID: $0.lot?.id, delta: $0.delta, reason: $0.reason, date: $0.date)
        }
        payload.wishlist = try context.fetch(FetchDescriptor<WishlistItem>()).map {
            WishlistDTO(id: $0.id, createdAt: $0.createdAt, name: $0.name, kindRaw: $0.kindRaw, price: .init($0.price), currency: $0.currency,
                        exchangeRate: .init($0.exchangeRate), taxPresetID: $0.taxPresetID, quantity: $0.quantity, url: $0.url, notes: $0.notes)
        }
        payload.taxPresets = try context.fetch(FetchDescriptor<TaxPreset>()).map {
            TaxPresetDTO(id: $0.id, createdAt: $0.createdAt, name: $0.name, components: $0.components.map(TaxComponentDTO.init),
                         isBuiltIn: $0.isBuiltIn, sortOrder: $0.sortOrder)
        }
        // Attachments: bytes go to their own files, one at a time.
        for a in try context.fetch(FetchDescriptor<FileAttachment>()) {
            var dto = AttachmentDTO(id: a.id, createdAt: a.createdAt, kindRaw: a.kindRaw, filename: a.filename, addedAt: a.addedAt)
            if let g = a.firearm { dto.owner = .firearm; dto.ownerID = g.id }
            else if let l = a.lot { dto.owner = .lot; dto.ownerID = l.id }
            else if let g = a.gear { dto.owner = .gear; dto.ownerID = g.id }
            if let data = a.data {
                let path = "attachments/\(a.id.uuidString)"
                try data.write(to: work.appending(path: path))
                dto.file = path
            }
            payload.attachments.append(dto)
        }

        let created = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        let manifest = BackupManifest(formatVersion: formatVersion, appVersion: appVersion, createdAt: created, counts: payload.counts)
        try encoder.encode(manifest).write(to: work.appending(path: "manifest.json"))
        try encoder.encode(payload).write(to: work.appending(path: "data.json"))
        try BackupArchive.write(directory: work, to: file)
        return manifest
    }

    // MARK: Read

    public static func readManifest(at file: URL) throws -> BackupManifest {
        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        try BackupArchive.extract(file, to: work, only: ["manifest.json"])
        return try loadManifest(in: work)
    }

    // MARK: Restore

    /// Replaces everything in `context` with the backup. Saves a safety backup of the current data first.
    /// On any failure, the current data is left as it was. Returns the safety backup's location.
    @discardableResult
    public static func restore(from file: URL, into context: ModelContext, appVersion: String, safetyBackupDirectory: URL) throws -> URL {
        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        try BackupArchive.extract(file, to: work)
        _ = try loadManifest(in: work)
        let payload: BackupPayload
        do {
            payload = try decoder.decode(BackupPayload.self, from: Data(contentsOf: work.appending(path: "data.json")))
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.corrupt("The backup's data couldn't be read.")
        }
        try validate(payload, in: work)

        try FileManager.default.createDirectory(at: safetyBackupDirectory, withIntermediateDirectories: true)
        let safety = safetyBackupDirectory.appending(path: "Before restore \(AutoBackupPolicy.fileName(for: .now))")
        try export(from: context, appVersion: appVersion, to: safety)

        do {
            try deleteEverything(in: context)
            try insert(payload, from: work, into: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return safety
    }

    // MARK: Helpers

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var c = encoder.singleValueContainer()
            try c.encode(f.string(from: date))
        }
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            if let date = f.date(from: text) { return date }
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: text) { return date }
            throw BackupError.corrupt("Bad date “\(text)”")
        }
        return d
    }

    private static func makeWorkDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ArmoryBackup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func loadManifest(in work: URL) throws -> BackupManifest {
        let url = work.appending(path: "manifest.json")
        guard let data = try? Data(contentsOf: url) else { throw BackupError.notABackup }
        guard let manifest = try? decoder.decode(BackupManifest.self, from: data) else {
            throw BackupError.corrupt("The backup's summary couldn't be read.")
        }
        guard manifest.formatVersion <= formatVersion else {
            throw BackupError.newerFormat(found: manifest.formatVersion, supported: formatVersion)
        }
        return manifest
    }

    private static func validate(_ p: BackupPayload, in work: URL) throws {
        func check(_ id: UUID?, in set: Set<UUID>, _ what: String) throws {
            if let id, !set.contains(id) { throw BackupError.corrupt("A \(what) reference is missing.") }
        }
        let calibers = Set(p.calibers.map(\.id)), firearms = Set(p.firearms.map(\.id)), lots = Set(p.lots.map(\.id))
        let gear = Set(p.gear.map(\.id)), trips = Set(p.trips.map(\.id)), entries = Set(p.tripEntries.map(\.id))
        for g in p.firearms { for c in g.caliberIDs { try check(c, in: calibers, "caliber") } }
        for l in p.lots { try check(l.caliberID, in: calibers, "caliber") }
        for g in p.gear { try check(g.firearmID, in: firearms, "firearm") }
        for e in p.tripEntries {
            try check(e.tripID, in: trips, "trip"); try check(e.firearmID, in: firearms, "firearm"); try check(e.caliberID, in: calibers, "caliber")
        }
        for dr in p.lotDraws { try check(dr.lotID, in: lots, "lot"); try check(dr.entryID, in: entries, "trip entry") }
        for a in p.adjustments { try check(a.lotID, in: lots, "lot") }
        for a in p.attachments {
            switch a.owner {
            case .firearm: try check(a.ownerID, in: firearms, "firearm")
            case .lot: try check(a.ownerID, in: lots, "lot")
            case .gear: try check(a.ownerID, in: gear, "gear")
            case nil: break
            }
            if let file = a.file {
                guard !file.contains(".."), FileManager.default.fileExists(atPath: work.appending(path: file).path) else {
                    throw BackupError.corrupt("A photo or document is missing from the backup.")
                }
            }
        }
    }

    private static func deleteEverything(in context: ModelContext) throws {
        func wipe<T: PersistentModel>(_: T.Type) throws { for m in try context.fetch(FetchDescriptor<T>()) { context.delete(m) } }
        try wipe(LotDraw.self); try wipe(RangeTripEntry.self); try wipe(RangeTrip.self); try wipe(StockAdjustment.self)
        try wipe(FileAttachment.self); try wipe(GearItem.self); try wipe(AmmoLot.self); try wipe(Firearm.self)
        try wipe(Caliber.self); try wipe(WishlistItem.self); try wipe(TaxPreset.self)
    }

    private static func insert(_ p: BackupPayload, from work: URL, into context: ModelContext) throws {
        var calibers: [UUID: Caliber] = [:], firearms: [UUID: Firearm] = [:], lots: [UUID: AmmoLot] = [:]
        var gear: [UUID: GearItem] = [:], trips: [UUID: RangeTrip] = [:], entries: [UUID: RangeTripEntry] = [:]

        for d in p.calibers {
            let c = Caliber(); c.id = d.id; c.createdAt = d.createdAt; c.name = d.name; c.colorIndex = d.colorIndex; c.targetRounds = d.targetRounds
            context.insert(c); calibers[d.id] = c
        }
        for d in p.firearms {
            let g = Firearm()
            g.id = d.id; g.createdAt = d.createdAt; g.make = d.make; g.model = d.model; g.nickname = d.nickname
            g.typeRaw = d.typeRaw; g.actionRaw = d.actionRaw; g.serialNumber = d.serialNumber
            g.classificationRaw = d.classificationRaw; g.barrelLength = d.barrelLength; g.condition = d.condition
            g.storageLocation = d.storageLocation; g.acquiredDate = d.acquiredDate; g.acquiredFrom = d.acquiredFrom
            g.cost = d.cost?.model; g.estimatedValue = d.estimatedValue?.value; g.valueUpdatedAt = d.valueUpdatedAt
            g.statusRaw = d.statusRaw; g.soldDate = d.soldDate; g.soldPrice = d.soldPrice?.value; g.notes = d.notes
            context.insert(g)
            g.calibers = d.caliberIDs.compactMap { calibers[$0] }
            firearms[d.id] = g
        }
        for d in p.lots {
            let l = AmmoLot()
            l.id = d.id; l.createdAt = d.createdAt; l.product = d.product; l.bulletWeight = d.bulletWeight
            l.ammoTypeRaw = d.ammoTypeRaw; l.quantityPurchased = d.quantityPurchased; l.quantityRemaining = d.quantityRemaining
            l.roundsPerBox = d.roundsPerBox; l.purchaseDate = d.purchaseDate; l.store = d.store; l.cost = d.cost?.model; l.notes = d.notes
            context.insert(l)
            l.caliber = d.caliberID.flatMap { calibers[$0] }
            lots[d.id] = l
        }
        for d in p.gear {
            let g = GearItem()
            g.id = d.id; g.createdAt = d.createdAt; g.name = d.name; g.category = d.category
            g.purchaseDate = d.purchaseDate; g.store = d.store; g.cost = d.cost?.model; g.notes = d.notes
            context.insert(g)
            g.firearm = d.firearmID.flatMap { firearms[$0] }
            gear[d.id] = g
        }
        for d in p.trips {
            let t = RangeTrip(); t.id = d.id; t.createdAt = d.createdAt; t.date = d.date; t.location = d.location; t.notes = d.notes
            context.insert(t); trips[d.id] = t
        }
        for d in p.tripEntries {
            let e = RangeTripEntry(); e.id = d.id; e.createdAt = d.createdAt; e.rounds = d.rounds
            context.insert(e)
            e.trip = d.tripID.flatMap { trips[$0] }
            e.firearm = d.firearmID.flatMap { firearms[$0] }
            e.caliber = d.caliberID.flatMap { calibers[$0] }
            entries[d.id] = e
        }
        for d in p.lotDraws {
            let dr = LotDraw(); dr.id = d.id; dr.createdAt = d.createdAt; dr.rounds = d.rounds; dr.costPerRoundAtTime = d.costPerRoundAtTime.value
            context.insert(dr)
            dr.lot = d.lotID.flatMap { lots[$0] }
            dr.entry = d.entryID.flatMap { entries[$0] }
        }
        for d in p.adjustments {
            let a = StockAdjustment(); a.id = d.id; a.createdAt = d.createdAt; a.delta = d.delta; a.reason = d.reason; a.date = d.date
            context.insert(a)
            a.lot = d.lotID.flatMap { lots[$0] }
        }
        for d in p.wishlist {
            let w = WishlistItem()
            w.id = d.id; w.createdAt = d.createdAt; w.name = d.name; w.kindRaw = d.kindRaw; w.price = d.price.value
            w.currency = d.currency; w.exchangeRate = d.exchangeRate.value; w.taxPresetID = d.taxPresetID
            w.quantity = d.quantity; w.url = d.url; w.notes = d.notes
            context.insert(w)
        }
        for d in p.taxPresets {
            let t = TaxPreset(); t.id = d.id; t.createdAt = d.createdAt; t.name = d.name
            t.components = d.components.map(\.model); t.isBuiltIn = d.isBuiltIn; t.sortOrder = d.sortOrder
            context.insert(t)
        }
        for d in p.attachments {
            let a = FileAttachment(); a.id = d.id; a.createdAt = d.createdAt; a.kindRaw = d.kindRaw; a.filename = d.filename; a.addedAt = d.addedAt
            if let file = d.file { a.data = try Data(contentsOf: work.appending(path: file), options: .mappedIfSafe) }
            context.insert(a)
            switch d.owner {
            case .firearm: a.firearm = d.ownerID.flatMap { firearms[$0] }
            case .lot: a.lot = d.ownerID.flatMap { lots[$0] }
            case .gear: a.gear = d.ownerID.flatMap { gear[$0] }
            case nil: break
            }
        }
    }
}
