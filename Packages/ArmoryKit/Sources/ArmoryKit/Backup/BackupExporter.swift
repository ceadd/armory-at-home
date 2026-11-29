import Foundation
import SwiftData

public enum BackupExporter {
    /// Writes a backup using its own model contexts, so it can run on any thread.
    /// Photos and documents are read in small batches so memory stays bounded.
    @discardableResult
    public static func export(container: ModelContainer, appVersion: String, to file: URL) throws -> BackupManifest {
        let context = ModelContext(container)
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
        // Attachments: bytes go to their own files, a few at a time, each batch in a fresh context.
        let attachmentIDs = try context.fetch(FetchDescriptor<FileAttachment>()).map(\.persistentModelID)
        var index = 0
        while index < attachmentIDs.count {
            let batch = attachmentIDs[index..<min(index + 8, attachmentIDs.count)]
            index += batch.count
            try autoreleasepool {
                let batchContext = ModelContext(container)
                for id in batch {
                    guard let a = batchContext.model(for: id) as? FileAttachment else { continue }
                    var dto = AttachmentDTO(id: a.id, createdAt: a.createdAt, kindRaw: a.kindRaw, filename: a.filename, addedAt: a.addedAt)
                    dto.sortOrder = a.sortOrder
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
            }
        }

        let created = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))
        let manifest = BackupManifest(formatVersion: BackupService.formatVersion, appVersion: appVersion, createdAt: created, counts: payload.counts)
        try encoder.encode(manifest).write(to: work.appending(path: "manifest.json"))
        try encoder.encode(payload).write(to: work.appending(path: "data.json"))
        try BackupArchive.writeAtomically(directory: work, to: file) { written in
            // Re-read what was written before replacing anything.
            let check = try BackupReader.readManifest(at: written)
            guard check.counts == manifest.counts else { throw BackupError.corrupt("The backup didn't verify.") }
        }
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
        return url
    }
}
