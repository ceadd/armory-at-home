import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

private func tmpDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "armory-tests-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func randomData(_ count: Int) -> Data {
    var rng = SystemRandomNumberGenerator()
    var data = Data(count: count)
    data.withUnsafeMutableBytes { buf in
        let words = buf.bindMemory(to: UInt64.self)
        for i in 0..<words.count { words[i] = rng.next() }
    }
    return data
}

@MainActor private struct Library {
    var serials: [String] = []
    var photoBytes: [Data] = []
    var tripCost: Decimal = 0
    var rounds: [Int] = []
}

/// A small library touching every model and relationship.
@MainActor @discardableResult private func makeLibrary(_ ctx: ModelContext, photoSize: Int = 64) throws -> Library {
    try ArmoryStore.seedTaxPresetsIfNeeded(ctx)
    let nine = Caliber(); nine.name = "9mm"; nine.targetRounds = 500; nine.colorIndex = 3; ctx.insert(nine)
    let ttwo = Caliber(); ttwo.name = ".22 LR"; ctx.insert(ttwo)
    func lot(_ c: Caliber, _ n: Int, _ total: String, _ day: Double) {
        let l = AmmoLot(); l.caliber = c; l.product = "Lot \(n)"; l.quantityPurchased = n; l.quantityRemaining = n
        l.purchaseDate = Date(timeIntervalSince1970: 1_750_000_000 + day * 86400)
        l.cost = try! TaxCalculator.breakdown(shelfPrice: d(total), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: bcTaxes)
        ctx.insert(l)
    }
    lot(nine, 100, "33.33", 1); lot(nine, 80, "29.99", 2); lot(ttwo, 500, "61.15", 3)
    var lib = Library()
    var guns: [Firearm] = []
    for (i, make) in ["Alpha", "Bravo"].enumerated() {
        let g = Firearm(); g.make = make; g.model = "M\(i)"; g.serialNumber = "SN-\(i)-\(make)"
        g.calibers = [i == 0 ? nine : ttwo]; g.estimatedValue = d("123.45"); g.classification = .restricted
        g.cost = .plain(d("999.99"), currency: "CAD")
        let photo = FileAttachment(); photo.kind = .photo; photo.filename = "p\(i).jpg"
        let bytes = randomData(photoSize); photo.data = bytes
        g.attachments = [photo]
        ctx.insert(g); guns.append(g)
        lib.serials.append(g.serialNumber); lib.photoBytes.append(bytes)
    }
    let scope = GearItem(); scope.name = "Scope"; scope.firearm = guns[0]; scope.cost = .plain(250, currency: "CAD"); ctx.insert(scope)
    let wish = WishlistItem(); wish.name = "More 9mm"; wish.price = d("79.96"); ctx.insert(wish)
    try ctx.save()
    let trip = RangeTrip(); trip.location = "Club"; ctx.insert(trip)
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: guns[0], caliber: nine, rounds: 120)], in: ctx)
    let adj = StockAdjustment(); adj.lot = ttwo.lots?.first; adj.delta = -5; adj.reason = "Dropped"; ctx.insert(adj)
    try ctx.save()
    lib.tripCost = trip.ammoCost
    lib.rounds = [nine.roundsOnHand, ttwo.roundsOnHand].sorted()
    return lib
}

@MainActor @Test func roundTripPreservesEverything() throws {
    let src = try makeTestContext()
    let lib = try makeLibrary(src)
    let file = tmpDir().appending(path: "a.armorybackup")
    let m = try BackupService.export(from: src, appVersion: "1.0.0", to: file)
    #expect(m.counts["firearms"] == 2)
    #expect(m.counts["attachments"] == 2)
    #expect(m.formatVersion == 1)
    #expect(try BackupService.readManifest(at: file) == m)

    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    let guns = try dst.fetch(FetchDescriptor<Firearm>(sortBy: [SortDescriptor(\.make)]))
    #expect(guns.map(\.serialNumber) == lib.serials)
    #expect(guns.map { $0.photos.first?.data } == lib.photoBytes.map { Optional($0) })
    #expect(guns[0].estimatedValue == d("123.45"))
    #expect(guns[0].classification == .restricted)
    #expect(guns[0].gear?.first?.name == "Scope")
    #expect(guns[0].sortedCalibers.map(\.name) == ["9mm"])
    let trip = try #require(try dst.fetch(FetchDescriptor<RangeTrip>()).first)
    #expect(trip.ammoCost == lib.tripCost)
    #expect(trip.entries?.first?.draws?.first?.lot != nil)
    #expect(try dst.fetch(FetchDescriptor<Caliber>()).map(\.roundsOnHand).sorted() == lib.rounds)
    let lot = try #require(try dst.fetch(FetchDescriptor<AmmoLot>(sortBy: [SortDescriptor(\.purchaseDate)])).first)
    #expect(lot.cost?.taxLines.map(\.amount) == [d("1.67"), d("2.33")])
    #expect(try dst.fetchCount(FetchDescriptor<StockAdjustment>()) == 1)
    #expect(try dst.fetch(FetchDescriptor<WishlistItem>()).first?.price == d("79.96"))
    #expect(try dst.fetchCount(FetchDescriptor<TaxPreset>()) == BuiltInTaxPresets.all.count)
}

@MainActor @Test func restoreTwiceNoDuplicates() throws {
    let src = try makeTestContext()
    try makeLibrary(src)
    let file = tmpDir().appending(path: "a.armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.0", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    #expect(try dst.fetchCount(FetchDescriptor<Firearm>()) == 2)
    #expect(try dst.fetchCount(FetchDescriptor<AmmoLot>()) == 3)
    #expect(try dst.fetchCount(FetchDescriptor<FileAttachment>()) == 2)
    #expect(try dst.fetchCount(FetchDescriptor<TaxPreset>()) == BuiltInTaxPresets.all.count)
}

@MainActor @Test func corruptFileLeavesDataUntouched() throws {
    let dst = try makeTestContext()
    try makeLibrary(dst)
    let bad = tmpDir().appending(path: "bad.armorybackup")
    try Data("nope".utf8).write(to: bad)
    #expect(throws: BackupError.notABackup) {
        try BackupService.restore(from: bad, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    }
    #expect(try dst.fetchCount(FetchDescriptor<Firearm>()) == 2)
}

@MainActor @Test func newerFormatRejected() throws {
    let dir = tmpDir()
    let manifest = BackupManifest(formatVersion: 2, appVersion: "9.0.0", createdAt: .now, counts: [:])
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    try encoder.encode(manifest).write(to: dir.appending(path: "manifest.json"))
    try Data("{}".utf8).write(to: dir.appending(path: "data.json"))
    let file = tmpDir().appending(path: "future.armorybackup")
    try BackupArchive.write(directory: dir, to: file)
    #expect(throws: BackupError.newerFormat(found: 2, supported: 1)) { try BackupService.readManifest(at: file) }
}

@MainActor @Test func safetyBackupWrittenBeforeRestore() throws {
    let src = try makeTestContext()
    let file = tmpDir().appending(path: "empty.armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.0", to: file) // an empty library
    let dst = try makeTestContext()
    try makeLibrary(dst)
    let safetyDir = tmpDir()
    let url = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: safetyDir)
    #expect(FileManager.default.fileExists(atPath: url.path))
    #expect(url.deletingLastPathComponent().standardizedFileURL == safetyDir.standardizedFileURL)
    #expect(try BackupService.readManifest(at: url).counts["firearms"] == 2)
    #expect(try dst.fetchCount(FetchDescriptor<Firearm>()) == 0)
}

@MainActor @Test func largeAttachmentRoundTrip() throws {
    let src = try makeTestContext()
    let lib = try makeLibrary(src, photoSize: 20 * 1024 * 1024)
    let file = tmpDir().appending(path: "big.armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.0", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    let guns = try dst.fetch(FetchDescriptor<Firearm>(sortBy: [SortDescriptor(\.make)]))
    #expect(guns[0].photos.first?.data == lib.photoBytes[0])
}

@Test func autoBackupDue() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(AutoBackupPolicy.isDue(last: nil, frequency: .daily, now: now))
    #expect(!AutoBackupPolicy.isDue(last: now - 23 * 3600, frequency: .daily, now: now))
    #expect(AutoBackupPolicy.isDue(last: now - 25 * 3600, frequency: .daily, now: now))
    #expect(!AutoBackupPolicy.isDue(last: now - 6 * 86400, frequency: .weekly, now: now))
    #expect(AutoBackupPolicy.isDue(last: now - 8 * 86400, frequency: .weekly, now: now))
}

@Test func backupFileNameIsSortable() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    let date = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 9, minute: 30))!
    #expect(AutoBackupPolicy.fileName(for: date) == "Armory Backup 2026-11-27 0930.armorybackup")
}

@Test func pruneKeepsNewest() throws {
    let dir = tmpDir()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let names = (0..<12).map { AutoBackupPolicy.fileName(for: start + Double($0) * 86400) }
    for name in names { try Data().write(to: dir.appending(path: name)) }
    try Data().write(to: dir.appending(path: "notes.txt"))
    let removed = try AutoBackupPolicy.prune(directory: dir, keep: 10)
    #expect(removed.map(\.lastPathComponent).sorted() == Array(names.prefix(2)))
    #expect(FileManager.default.fileExists(atPath: dir.appending(path: "notes.txt").path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).count == 11)
}

// MARK: Review fixes

@Test func failedWriteKeepsExistingBackup() throws {
    let dir = tmpDir()
    let src = tmpDir()
    try Data("{}".utf8).write(to: src.appending(path: "manifest.json"))
    let file = dir.appending(path: "keep.armorybackup")
    try Data("old backup".utf8).write(to: file)
    #expect(throws: BackupError.self) {
        try BackupArchive.writeAtomically(directory: src, to: file) { _ in throw BackupError.corrupt("injected") }
    }
    #expect(try Data(contentsOf: file) == Data("old backup".utf8))
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["keep.armorybackup"])
}

@Test(arguments: [("../../Library/evil.store", "evil.store"), ("receipt.pdf", "receipt.pdf"), ("a/b/c.jpg", "c.jpg"),
                  ("..", "Attachment"), ("", "Attachment"), ("..\\..\\x.pdf", "x.pdf")])
func safeFilenames(input: String, expected: String) {
    #expect(FileAttachment.safeFilename(input) == expected)
}

@MainActor @Test func restoreSanitizesFilenames() throws {
    let src = try makeTestContext()
    try makeLibrary(src)
    let photo = try #require(try src.fetch(FetchDescriptor<FileAttachment>()).first)
    photo.filename = "../../Library/Application Support/evil.store"
    try src.save()
    let file = tmpDir().appending(path: "a.armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.0", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0", safetyBackupDirectory: tmpDir())
    let names = try dst.fetch(FetchDescriptor<FileAttachment>()).map(\.filename)
    #expect(names.contains("evil.store"))
    #expect(!names.contains { $0.contains("/") || $0.contains("..") })
}

@Test func pruneIgnoresManualBackups() throws {
    let dir = tmpDir()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let manual = AutoBackupPolicy.manualFileName(for: start)
    #expect(manual != AutoBackupPolicy.fileName(for: start))
    try Data().write(to: dir.appending(path: manual))
    for i in 1...3 { try Data().write(to: dir.appending(path: AutoBackupPolicy.fileName(for: start + Double(i) * 86400))) }
    try AutoBackupPolicy.prune(directory: dir, keep: 1)
    #expect(FileManager.default.fileExists(atPath: dir.appending(path: manual).path))
}

private func footprint() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
    }
    return kr == KERN_SUCCESS ? Int(info.phys_footprint) : 0
}

/// Runs in its own process: memory is measured for the whole process, and other tests running at the same time would change it.
@Test func exportKeepsMemoryBounded() async throws {
    await #expect(processExitsWith: .success) {
        let storeURL = tmpDir().appending(path: "big.store")
        do {
            let container = try ArmoryStore.makeContainer(url: storeURL)
            for batch in 0..<5 {
                let ctx = ModelContext(container)
                let g = Firearm(); g.make = "Batch \(batch)"; ctx.insert(g)
                for _ in 0..<5 {
                    let a = FileAttachment(); a.kind = .photo; a.filename = "p.jpg"; a.data = randomData(12 * 1024 * 1024)
                    ctx.insert(a); a.firearm = g
                }
                try ctx.save()
            }
        }
        let container = try ArmoryStore.makeContainer(url: storeURL)
        let before = footprint()
        let file = tmpDir().appending(path: "big.armorybackup")
        let m = try await BackupExporter.exportInBackground(container: container, appVersion: "1.0.0", to: file)
        let after = footprint()
        #expect(m.counts["attachments"] == 25)
        #expect(after - before < 150 * 1024 * 1024, "export kept \((after - before) / 1_048_576) MB after returning (300 MB of photos)")
    }
}

@MainActor @Test func gearValueSurvivesBackup() throws {
    let src = try makeTestContext()
    let g = GearItem(); g.name = "Red dot"; g.category = "Optics"; g.estimatedValue = d("249.99"); g.valueUpdatedAt = Date(timeIntervalSince1970: 1_800_000_000)
    src.insert(g); try src.save()
    let file = tmpDir().appending(path: "g.armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.2", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.2", safetyBackupDirectory: tmpDir())
    let back = try #require(try dst.fetch(FetchDescriptor<GearItem>()).first)
    #expect(back.estimatedValue == d("249.99"))
    #expect(back.valueUpdatedAt == Date(timeIntervalSince1970: 1_800_000_000))
}

@Test func safetyBackupsArePruned() throws {
    let dir = tmpDir()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let names = (0..<8).map { "Before restore " + AutoBackupPolicy.fileName(for: start + Double($0) * 86400) }
    for n in names { try Data().write(to: dir.appending(path: n)) }
    try Data().write(to: dir.appending(path: "keep me.txt"))
    let removed = try AutoBackupPolicy.pruneSafetyBackups(directory: dir, keep: 5)
    #expect(removed.map(\.lastPathComponent).sorted() == Array(names.prefix(3)))
    #expect(FileManager.default.fileExists(atPath: dir.appending(path: "keep me.txt").path))
}

@MainActor @Test func cannotDeleteCaliberUsedByTrips() throws {
    let ctx = try makeTestContext()
    let c = Caliber(); c.name = "9mm"; ctx.insert(c)
    #expect(c.isInUse == false)
    let lot = AmmoLot(); lot.caliber = c; lot.quantityPurchased = 10; lot.quantityRemaining = 10; lot.cost = .plain(5, currency: "CAD"); ctx.insert(lot)
    let trip = RangeTrip()
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: c, rounds: 5, lot: lot)], in: ctx)
    ctx.delete(lot); try ctx.save()
    #expect(c.isInUse) // a trip still refers to it
}
