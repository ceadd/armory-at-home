import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

@MainActor private func gun(_ ctx: ModelContext, _ names: [String]) throws -> Firearm {
    let g = Firearm(); g.make = "Test"; ctx.insert(g)
    for (i, n) in names.enumerated() {
        let a = FileAttachment(); a.kind = .photo; a.filename = n
        a.addedAt = Date(timeIntervalSince1970: 1_000 + Double(i))
        ctx.insert(a); a.firearm = g
    }
    try ctx.save()
    return g
}

@MainActor @Test func photosKeepAddedOrderUntilMoved() throws {
    let ctx = try makeTestContext()
    let g = try gun(ctx, ["a", "b", "c"])
    #expect(g.photos.map(\.filename) == ["a", "b", "c"])
}

@MainActor @Test func movingAPhotoToTheFrontMakesItTheCover() throws {
    let ctx = try makeTestContext()
    let g = try gun(ctx, ["a", "b", "c"])
    g.movePhoto(g.photos[2].id, to: 0)
    #expect(g.photos.map(\.filename) == ["c", "a", "b"])
    g.movePhoto(g.photos[0].id, to: 2) // and back to the end
    #expect(g.photos.map(\.filename) == ["a", "b", "c"])
    g.movePhoto(g.photos[0].id, to: 99) // clamped
    #expect(g.photos.map(\.filename) == ["b", "c", "a"])
    g.movePhoto(UUID(), to: 0) // unknown id: nothing happens
    #expect(g.photos.map(\.filename) == ["b", "c", "a"])
}

@MainActor @Test func newPhotosGoToTheEndAfterReordering() throws {
    let ctx = try makeTestContext()
    let g = try gun(ctx, ["a", "b"])
    g.movePhoto(g.photos[1].id, to: 0)
    let n = FileAttachment(); n.kind = .photo; n.filename = "new"; n.sortOrder = g.nextPhotoOrder
    ctx.insert(n); n.firearm = g
    #expect(g.photos.map(\.filename) == ["b", "a", "new"])
}

@MainActor @Test func removingAPhotoDeletesItAndKeepsTheRestInOrder() throws {
    let ctx = try makeTestContext()
    let g = try gun(ctx, ["a", "b", "c"])
    g.removePhoto(g.photos[0], in: ctx)
    try ctx.save()
    #expect(g.photos.map(\.filename) == ["b", "c"])
    #expect(try ctx.fetchCount(FetchDescriptor<FileAttachment>()) == 2)
}

@MainActor @Test func photoOrderSurvivesBackup() throws {
    let ctx = try makeTestContext()
    let g = try gun(ctx, ["a", "b", "c"])
    g.movePhoto(g.photos[2].id, to: 0)
    try ctx.save()
    let file = FileManager.default.temporaryDirectory.appending(path: "order-\(UUID().uuidString).armorybackup")
    _ = try BackupService.export(from: ctx, appVersion: "1.0.8", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.8",
                                  safetyBackupDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    #expect(try dst.fetch(FetchDescriptor<Firearm>()).first?.photos.map(\.filename) == ["c", "a", "b"])
}

@Test func columnWidthStaysInsideItsLimits() {
    func w(_ proposed: Double, total: Double) -> Double {
        ColumnWidth.clamp(proposed, min: 260, max: 460, total: total, otherMin: 420)
    }
    #expect(w(330, total: 1200) == 330)
    #expect(w(100, total: 1200) == 260)
    #expect(w(900, total: 1200) == 460)
    #expect(w(460, total: 800) == 380)   // the other column keeps its minimum
    #expect(w(460, total: 600) == 260)   // too narrow for both: never below the minimum
}
