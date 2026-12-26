import Foundation
import SwiftData

/// Records are always read on the main actor, where the app changes them: reading a record that another
/// thread is deleting stops the app. Only writing and compressing files happens in the background.
public enum BackupExporter {
    /// Backs up without blocking the app: photos are read one at a time, and files are written off the main thread.
    @discardableResult
    public static func exportInBackground(container: ModelContainer, appVersion: String, to file: URL) async throws -> BackupManifest {
        var payload = try await snapshot(container)
        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        ArmoryLog.backup.notice("Records read, copying \(payload.attachments.count, privacy: .public) photos and documents")
        var kept: [AttachmentDTO] = []
        var missing: [String] = []
        for dto in payload.attachments {
            switch try await readFile(dto.id, container: container) {
            case .deleted: continue // removed while the backup was running
            case .missing: missing.append(dto.filename); kept.append(dto)
            case let .data(data): kept.append(try store(data, for: dto, in: work))
            }
        }
        payload.attachments = kept
        ArmoryLog.backup.notice("Files copied, compressing")
        return try write(payload, missing: missing, appVersion: appVersion, work: work, to: file)
    }

    /// The same backup, all at once on the main thread (used before a restore).
    @discardableResult
    @MainActor public static func export(container: ModelContainer, appVersion: String, to file: URL) throws -> BackupManifest {
        var payload = try snapshot(container)
        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        ArmoryLog.backup.notice("Records read, copying \(payload.attachments.count, privacy: .public) photos and documents")
        var kept: [AttachmentDTO] = []
        var missing: [String] = []
        for dto in payload.attachments {
            try autoreleasepool {
                switch try readFile(dto.id, container: container) {
                case .deleted: break
                case .missing: missing.append(dto.filename); kept.append(dto)
                case let .data(data): kept.append(try store(data, for: dto, in: work))
                }
            }
        }
        payload.attachments = kept
        ArmoryLog.backup.notice("Files copied, compressing")
        return try write(payload, missing: missing, appVersion: appVersion, work: work, to: file)
    }

    private enum FileContents: Sendable { case data(Data), missing, deleted }

    /// One attachment's bytes, read in a fresh context so memory stays bounded.
    @MainActor private static func readFile(_ id: UUID, container: ModelContainer) throws -> FileContents {
        try autoreleasepool {
            let context = ModelContext(container)
            guard let a = try context.fetch(FetchDescriptor<FileAttachment>(predicate: #Predicate { $0.id == id })).first else { return .deleted }
            return a.contents.map { .data($0) } ?? .missing
        }
    }

    private static func store(_ data: Data, for dto: AttachmentDTO, in work: URL) throws -> AttachmentDTO {
        var dto = dto
        let path = "attachments/\(dto.id.uuidString)"
        try data.write(to: work.appending(path: path))
        dto.file = path
        return dto
    }

    /// Everything except the photos' and documents' bytes.
    @MainActor static func snapshot(_ container: ModelContainer) throws -> BackupPayload {
        let context = ModelContext(container)
        var payload = BackupPayload()
        payload.calibers = try context.fetch(FetchDescriptor<Caliber>()).map {
            CaliberDTO(id: $0.id, createdAt: $0.createdAt, name: $0.name, colorIndex: $0.colorIndex, targetRounds: $0.targetRounds)
        }
        payload.firearms = try context.fetch(FetchDescriptor<Firearm>()).map { g in
            FirearmDTO(id: g.id, createdAt: g.createdAt, make: g.make, model: g.model, nickname: g.nickname,
                       typeRaw: g.typeRaw, actionRaw: g.actionRaw, caliberIDs: (g.calibers ?? []).map(\.id),
                       serialNumber: g.serialNumber, classificationRaw: g.classificationRaw, barrelLength: g.barrelLength,
                       condition: g.condition, storageLocation: g.storageLocation, yearMade: g.yearMade, acquiredDate: g.acquiredDate,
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
                    purchaseDate: g.purchaseDate, store: g.store, cost: g.cost.map(CostDTO.init), notes: g.notes,
                    estimatedValue: g.estimatedValue.map(ExactDecimal.init), valueUpdatedAt: g.valueUpdatedAt,
                    quantity: g.quantity, capacity: g.capacity, includedWithFirearm: g.includedWithFirearm)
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
        payload.attachments = try context.fetch(FetchDescriptor<FileAttachment>()).map { a in
            var dto = AttachmentDTO(id: a.id, createdAt: a.createdAt, kindRaw: a.kindRaw, filename: a.filename, addedAt: a.addedAt)
            dto.sortOrder = a.sortOrder
            if let g = a.firearm { dto.owner = .firearm; dto.ownerID = g.id }
            else if let l = a.lot { dto.owner = .lot; dto.ownerID = l.id }
            else if let g = a.gear { dto.owner = .gear; dto.ownerID = g.id }
            return dto
        }
        return payload
    }

    private static func write(_ payload: BackupPayload, missing: [String], appVersion: String, work: URL, to file: URL) throws -> BackupManifest {
        let created = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        let manifest = BackupManifest(formatVersion: BackupService.formatVersion, appVersion: appVersion, createdAt: created, counts: payload.counts,
                                      missingFiles: missing.isEmpty ? nil : missing)
        try encoder.encode(manifest).write(to: work.appending(path: "manifest.json"))
        try encoder.encode(payload).write(to: work.appending(path: "data.json"))
        try BackupArchive.writeAtomically(directory: work, to: file) { written in
            // Re-read what was written before replacing anything.
            let check = try BackupReader.readManifest(at: written)
            guard check.counts == manifest.counts else { throw BackupError.corrupt("The backup didn't verify.") }
        }
        ArmoryLog.backup.notice("Backup file written and checked")
        return manifest
    }

    static var encoder: JSONEncoder {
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

    static func makeWorkDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ArmoryBackup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: url.appending(path: "attachments"), withIntermediateDirectories: true)
        return url
    }
}
