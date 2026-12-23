import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

// One test (or more) for each problem found in the December 2026 audit.

private func folder() throws -> URL {
    let u = FileManager.default.temporaryDirectory.appending(path: "ArmoryAuditTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}
private func randomBytes(_ n: Int) -> Data { Data((0..<n / 8).flatMap { _ in withUnsafeBytes(of: UInt64.random(in: 0 ... .max), Array.init) }) }
private func exists(_ u: URL) -> Bool { FileManager.default.fileExists(atPath: u.path) }

/// A library on disk with one 1 MB document (large enough to be stored outside the database).
@MainActor private func libraryWithDocument(in dir: URL) throws -> ModelContainer {
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: LibraryMigration.storeName))
    let a = FileAttachment(); a.kind = .document; a.filename = "receipt.pdf"; a.setData(randomBytes(1_000_000))
    container.mainContext.insert(a)
    try container.mainContext.save()
    return container
}

// MARK: Backups

@Test func failedBackupKeepsTheOldFile() throws {
    let dir = try folder(), work = try folder()
    try Data("new".utf8).write(to: work.appending(path: "manifest.json"))
    let file = dir.appending(path: "My.armorybackup")
    try Data("old backup".utf8).write(to: file)
    #expect(throws: BackupError.self) {
        try BackupArchive.writeAtomically(directory: work, to: file) { _ in throw BackupError.notABackup }
    }
    #expect(try Data(contentsOf: file) == Data("old backup".utf8))
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["My.armorybackup"]) // no leftovers
    try BackupArchive.writeAtomically(directory: work, to: file) { _ in }
    #expect(try Data(contentsOf: file) != Data("old backup".utf8))
}

@MainActor @Test func backupToAFullDriveKeepsTheOldFile() throws {
    let dir = try folder(), image = dir.appending(path: "s.dmg"), mount = dir.appending(path: "m")
    func hdiutil(_ args: [String]) throws -> Int32 {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil"); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit(); return p.terminationStatus
    }
    try #require(try hdiutil(["create", "-size", "6m", "-fs", "HFS+", "-volname", "ArmoryTest", image.path]) == 0)
    try #require(try hdiutil(["attach", "-nobrowse", "-mountpoint", mount.path, image.path]) == 0)
    defer { _ = try? hdiutil(["detach", mount.path, "-force"]) }
    let file = mount.appending(path: "My.armorybackup")
    let c = try makeTestContext()
    try BackupService.export(from: c, appVersion: "1", to: file)
    let before = try Data(contentsOf: file)
    try BackupService.export(from: c, appVersion: "2", to: file) // replacing works across drives
    #expect(try BackupService.readManifest(at: file).appVersion == "2")
    let a = FileAttachment(); a.kind = .document; a.setData(randomBytes(10_000_000)); c.insert(a); try c.save()
    #expect(throws: (any Error).self) { try BackupService.export(from: c, appVersion: "3", to: file) }
    #expect(try BackupService.readManifest(at: file).appVersion == "2")
    #expect(before.count > 0)
}

@MainActor @Test func quickRestoresKeepEverySafetyCopy() throws {
    let dir = try folder(), safe = dir.appending(path: "safe")
    func backup(_ name: String) throws -> URL {
        let c = try makeTestContext(); let g = Firearm(); g.model = name; c.insert(g)
        let f = dir.appending(path: "\(name).armorybackup"); try BackupService.export(from: c, appVersion: "1", to: f); return f
    }
    let a = try backup("A"), b = try backup("B")
    let c = try makeTestContext(); let g = Firearm(); g.model = "Original"; c.insert(g); try c.save()
    let first = try BackupService.restore(from: a, into: c, appVersion: "1", safetyBackupDirectory: safe)
    let second = try BackupService.restore(from: b, into: c, appVersion: "1", safetyBackupDirectory: safe)
    #expect(first != second)
    let check = try makeTestContext()
    _ = try BackupService.restore(from: first, into: check, appVersion: "1", safetyBackupDirectory: dir.appending(path: "x"))
    #expect(try check.fetch(FetchDescriptor<Firearm>()).map(\.model) == ["Original"])
}

@Test func safetyCopiesInTheSameSecondSortInOrder() throws {
    let dir = try folder(), now = Date(timeIntervalSince1970: 1_800_000_000)
    var made: [String] = []
    for _ in 0..<3 {
        let u = AutoBackupPolicy.newSafetyBackupURL(in: dir, date: now)
        try Data().write(to: u); made.append(u.lastPathComponent)
    }
    #expect(made == made.sorted() && Set(made).count == 3)
    try AutoBackupPolicy.pruneSafetyBackups(directory: dir, keep: 1)
    #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == [made[2]])
}

@MainActor @Test func deletingDuringABackupIsSafe() async throws {
    let dir = try folder()
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: "a.store"))
    let c = container.mainContext
    var all: [FileAttachment] = []
    for i in 0..<40 {
        let a = FileAttachment(); a.kind = .document; a.filename = "\(i)"; a.setData(randomBytes(300_000)); c.insert(a); all.append(a)
    }
    try c.save()
    let file = dir.appending(path: "b.armorybackup")
    let backup = Task.detached { try await BackupExporter.exportInBackground(container: container, appVersion: "1", to: file) }
    for a in all.reversed() { // delete while it runs
        c.delete(a); try c.save()
        await Task.yield()
    }
    let m = try await backup.value
    #expect(m.missingFiles == nil)
    let back = try makeTestContext()
    _ = try BackupService.restore(from: file, into: back, appVersion: "1", safetyBackupDirectory: dir.appending(path: "x"))
    #expect(try back.fetchCount(FetchDescriptor<FileAttachment>()) == m.counts["attachments"])
}

@MainActor @Test func backupReportsMissingFiles() async throws {
    let dir = try folder()
    do { _ = try libraryWithDocument(in: dir) }
    let external = dir.appending(path: "\(LibraryMigration.supportName)/_EXTERNAL_DATA")
    for n in try FileManager.default.contentsOfDirectory(atPath: external.path) { try FileManager.default.removeItem(at: external.appending(path: n)) }
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: LibraryMigration.storeName))
    let file = dir.appending(path: "b.armorybackup")
    #expect(try await BackupExporter.exportInBackground(container: container, appVersion: "1", to: file).missingFiles == ["receipt.pdf"])
    #expect(try BackupService.readManifest(at: file).missingFiles == ["receipt.pdf"])
}

// MARK: Library recovery

@MainActor @Test func setAsideLibraryKeepsItsDocuments() throws {
    let dir = try folder()
    do { _ = try libraryWithDocument(in: dir) }
    let moved = try LibraryMigration.moveAside(in: dir, stamp: "2026-12-23 1200")
    #expect(!exists(dir.appending(path: LibraryMigration.storeName)) && !exists(dir.appending(path: LibraryMigration.supportName)))
    let old = try ArmoryStore.makeContainer(url: moved)
    #expect(try old.mainContext.fetch(FetchDescriptor<FileAttachment>()).first?.data?.count == 1_000_000)
}

@Test func failedSwitchPutsTheCurrentLibraryBack() throws {
    let legacy = try folder(), dest = try folder()
    let store = dest.appending(path: LibraryMigration.storeName)
    try Data("current".utf8).write(to: store)
    try Data("wal".utf8).write(to: dest.appending(path: LibraryMigration.storeName + "-wal"))
    #expect(throws: (any Error).self) { try LibraryMigration.replaceWithLegacy(from: legacy, to: dest, asideName: "aside") }
    #expect(try String(contentsOf: store, encoding: .utf8) == "current")

    // The copy itself fails partway (an unreadable file).
    try Data("old".utf8).write(to: legacy.appending(path: LibraryMigration.storeName))
    let locked = legacy.appending(path: LibraryMigration.storeName + "-wal")
    try Data("x".utf8).write(to: locked)
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
    #expect(throws: (any Error).self) { try LibraryMigration.replaceWithLegacy(from: legacy, to: dest, asideName: "aside") }
    #expect(try String(contentsOf: store, encoding: .utf8) == "current")
    #expect(try String(contentsOf: dest.appending(path: LibraryMigration.storeName + "-wal"), encoding: .utf8) == "wal")
    #expect(!exists(dest.appending(path: "aside")))
}

// MARK: Money

@MainActor @Test func editingKeepsTheTaxThatWasCharged() throws {
    let c = try makeTestContext()
    let p = TaxPreset(); p.components = [TaxComponent(label: "GST", rate: d("0.05")), TaxComponent(label: "PST", rate: d("0.07"))]; c.insert(p)
    let paid = try TaxCalculator.breakdown(shelfPrice: 1000, currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: p.components)
    func entry(_ presets: [TaxPreset]) -> CostEntry { .from(paid, home: "CAD", defaultRate: "1.40", defaultPresetID: nil, presets: presets) }

    #expect(entry([p]).taxPresetID == p.id && entry([p]).recordedTaxes == nil)
    #expect(entry([]).evaluate(home: "CAD", presets: []).breakdown == paid) // preset deleted
    p.components[1].rate = d("0.08") // preset changed
    var e = entry([p])
    #expect(e.evaluate(home: "CAD", presets: [p]).breakdown == paid)
    e.priceText = "2000"
    #expect(e.evaluate(home: "CAD", presets: [p]).breakdown?.total == 2240)
    e.taxPresetID = nil // choosing No tax still works
    #expect(e.evaluate(home: "CAD", presets: [p]).breakdown?.total == 2000)
}

@MainActor @Test func correctingAPriceUpdatesPastTrips() throws {
    let c = try makeTestContext()
    let k = Caliber(); c.insert(k)
    let lot = AmmoLot(); lot.quantityPurchased = 100; lot.quantityRemaining = 100; lot.cost = .plain(500, currency: "CAD"); c.insert(lot); lot.caliber = k
    let trip = RangeTrip()
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: k, rounds: 50, lot: lot)], in: c)
    lot.cost = .plain(50, currency: "CAD")
    lot.updateTripCosts()
    #expect(trip.ammoCost == 25)
    lot.cost = nil
    lot.updateTripCosts() // no price recorded: keep what the trip had
    #expect(trip.ammoCost == 25)
}

@Test func hugePricesAreRefused() {
    let en = Locale(identifier: "en_CA")
    #expect(MoneyParser.parse("999999999999999999999", locale: en) == nil)
    #expect(MoneyParser.parse(String(repeating: "9", count: 300), locale: en) == nil)
    #expect(MoneyParser.parse("1,000,000,000", locale: en) == 1_000_000_000)
    #expect(PriceComparison.percentChange(from: d("0.000001"), to: d("1000000000000000000")) == 999_999)
    #expect(PriceComparison.percentChange(from: d("0.10"), to: d("0.12")) == 20)
    #expect(PriceComparison.percentChange(from: 0, to: 5) == 0)
}

// MARK: Range trips

@MainActor @Test func tripWithADeletedPurchaseCanStillBeEdited() throws {
    let c = try makeTestContext()
    let k = Caliber(); c.insert(k)
    func lot(_ price: Decimal) -> AmmoLot {
        let l = AmmoLot(); l.quantityPurchased = 100; l.quantityRemaining = 100; l.cost = .plain(price, currency: "CAD"); c.insert(l); l.caliber = k; return l
    }
    let gone = lot(100), other = lot(20)
    let trip = RangeTrip()
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: k, rounds: 30, lot: gone), TripLine(firearm: nil, caliber: k, rounds: 10, lot: other)], in: c)
    c.delete(gone); try c.save()
    let rows = (trip.entries ?? []).sorted { $0.createdAt < $1.createdAt }
    let kept = try #require(rows.first)
    #expect(kept.chosenLot == nil)

    // Change the other row, add one, and set a firearm on the kept row.
    let gun = Firearm(); c.insert(gun)
    try RangeTripEditor.save(trip, lines: [
        TripLine(firearm: gun, caliber: k, rounds: 30, keeping: kept),
        TripLine(firearm: nil, caliber: k, rounds: 20, lot: other), TripLine(firearm: nil, caliber: k, rounds: 5, lot: other),
    ], in: c)
    let after = (trip.entries ?? []).sorted { $0.createdAt < $1.createdAt }
    #expect(after.map(\.rounds) == [30, 20, 5])
    #expect(after.first?.id == kept.id && after.first?.firearm?.id == gun.id && after.first?.ammoCost == 30)
    #expect(other.quantityRemaining == 75)
    #expect(try c.fetchCount(FetchDescriptor<LotDraw>()) == 3)

    // A kept row can't quietly change its rounds.
    #expect(throws: InventoryError.invalidRounds) {
        try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: k, rounds: 31, keeping: kept)], in: c)
    }
    // Removing the kept row leaves stock alone.
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: k, rounds: 5, lot: other)], in: c)
    #expect(other.quantityRemaining == 95 && trip.totalRounds == 5)
}

// MARK: Links

@Test func updatesOnlyComeFromGitHub() {
    func ok(_ s: String) -> Bool { UpdateInstaller.isTrustedDownload(URL(string: s)!) }
    #expect(ok("https://github.com/a/b.dmg") && ok("https://objects.githubusercontent.com/x"))
    #expect(!ok("https://evilgithub.com/b.dmg") && !ok("http://github.com/b.dmg") && !ok("https://github.com.evil.com/b.dmg"))
}

@Test func wishlistLinksWork() {
    #expect(WebLink.url(from: " example.com/item?id=1 ")?.absoluteString == "https://example.com/item?id=1")
    #expect(WebLink.url(from: "http://example.com")?.absoluteString == "http://example.com")
    #expect(WebLink.url(from: "file:///etc/hosts") == nil && WebLink.url(from: "") == nil && WebLink.url(from: "see store") == nil)
}
