import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

private func tempFolder() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appending(path: "RestoreSafety-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// What macOS 27 returns for a photo whose file is gone: a marker, the file's name, and a zero.
private func fileReference() -> Data { Data([2]) + Data(UUID().uuidString.utf8) + Data([0]) }

@MainActor @Test func aFileReferenceIsNotAPhoto() {
    let a = FileAttachment()
    a.data = fileReference()
    #expect(a.contents == nil)
    a.data = Data([1, 2, 3])
    #expect(a.contents == Data([1, 2, 3]))
    a.data = Data([2]) + Data(repeating: 65, count: 36) + Data([0]) // same shape, not a file name
    #expect(a.contents != nil)
    a.data = nil
    #expect(a.contents == nil)
}

@MainActor @Test func sizeIsNotFilledInFromAFileReference() throws {
    let c = try makeTestContext()
    let a = FileAttachment(); a.filename = "p.jpg"; a.data = fileReference()
    c.insert(a); try c.save()
    #expect(try ArmoryStore.backfillAttachmentInfo(c) == 0)
    #expect(a.byteCount == 0)
}

@MainActor @Test func recordsKnowWhenTheyAreGone() throws {
    let dir = try tempFolder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: "a.store"))
    let c = container.mainContext
    let kept = Firearm(), deleted = Firearm()
    kept.make = "Kept"; deleted.make = "Deleted"
    c.insert(kept); c.insert(deleted); try c.save()
    #expect(!kept.isGone && !deleted.isGone)
    c.delete(deleted)
    #expect(deleted.isGone)
    try c.save()
    #expect(deleted.isGone && !kept.isGone)
    let file = dir.appending(path: "b.armorybackup")
    try BackupService.export(from: c, appVersion: "1", to: file)
    try BackupService.restore(from: file, into: c, appVersion: "1", safetyBackupDirectory: dir.appending(path: "s"))
    #expect(kept.isGone)
}

@MainActor @Test func backgroundRestoreMatchesTheBackup() async throws {
    let dir = try tempFolder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: "a.store"))
    let c = container.mainContext
    try DemoLibrary.populate(c, now: .now)
    let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
    let photo = FileAttachment(); photo.kind = .photo; photo.filename = "p.png"; photo.setData(png)
    c.insert(photo); photo.firearm = try c.fetch(FetchDescriptor<Firearm>()).first
    try c.save()
    let file = dir.appending(path: "b.armorybackup")
    let counts = try BackupService.export(from: c, appVersion: "1", to: file).counts
    let extra = Firearm(); extra.make = "Added later"; c.insert(extra) // not saved yet: the safety copy must still have it

    let safety = try await BackupService.restoreInBackground(from: file, into: c, appVersion: "1", safetyBackupDirectory: dir.appending(path: "s"))
    #expect(try c.fetchCount(FetchDescriptor<Firearm>()) == counts["firearms"])
    #expect(try BackupService.readManifest(at: safety).counts["firearms"] == counts["firearms"]! + 1)
    let back = try #require(try c.fetch(FetchDescriptor<FileAttachment>(predicate: #Predicate { $0.filename == "p.png" })).first)
    #expect(back.contents == png && back.byteCount == png.count && back.thumbnail != nil && back.firearm != nil)
}

@MainActor @Test func failedBackgroundRestoreChangesNothing() async throws {
    let dir = try tempFolder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let container = try ArmoryStore.makeContainer(url: dir.appending(path: "a.store"))
    let c = container.mainContext
    let g = Firearm(); g.make = "Mine"; c.insert(g); try c.save()
    let bad = dir.appending(path: "bad.armorybackup")
    try Data("not a backup".utf8).write(to: bad)
    await #expect(throws: (any Error).self) {
        try await BackupService.restoreInBackground(from: bad, into: c, appVersion: "1", safetyBackupDirectory: dir.appending(path: "s"))
    }
    #expect(!g.isGone && g.make == "Mine")
}
