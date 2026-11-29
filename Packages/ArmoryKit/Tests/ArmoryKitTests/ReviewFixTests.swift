import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import ArmoryKit

@Test func wishlistPricesConvertBothWays() {
    #expect(WishlistMath.orderPrice(each: 20, quantity: 10) == 200)
    #expect(WishlistMath.eachPrice(order: d("79.96"), quantity: 4) == d("19.99"))
    #expect(WishlistMath.eachPrice(order: 100, quantity: 3) == d("33.33"))
    #expect(WishlistMath.eachPrice(order: 50, quantity: 0) == 50)
    #expect(WishlistMath.orderPrice(each: 50, quantity: 0) == 50)
}

@MainActor @Test func usedLotCannotChangeCaliber() throws {
    let ctx = try makeTestContext()
    let c = Caliber(); c.name = "9mm"; ctx.insert(c)
    let lot = AmmoLot(); lot.caliber = c; lot.quantityPurchased = 100; lot.quantityRemaining = 100; lot.cost = .plain(30, currency: "CAD")
    ctx.insert(lot)
    #expect(lot.canChangeCaliber)
    let trip = RangeTrip()
    try RangeTripEditor.save(trip, lines: [TripLine(firearm: nil, caliber: c, rounds: 10)], in: ctx)
    #expect(!lot.canChangeCaliber)
}

private func pngData(width: Int, height: Int) -> Data {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    return out as Data
}

@Test func photosGetSmallThumbnails() throws {
    let a = FileAttachment()
    a.kind = .photo
    let big = pngData(width: 2000, height: 1000)
    a.setData(big)
    #expect(a.byteCount == big.count)
    let thumb = try #require(a.thumbnail)
    let src = try #require(CGImageSourceCreateWithData(thumb as CFData, nil))
    let props = try #require(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])
    let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
    let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
    #expect(max(w, h) <= 256 && max(w, h) > 0)
}

@Test func documentsGetSizeButNoThumbnail() {
    let a = FileAttachment()
    a.kind = .document
    a.setData(Data("%PDF-1.4 test".utf8))
    #expect(a.byteCount == 13)
    #expect(a.thumbnail == nil)
}

@MainActor @Test func restoreRebuildsThumbnails() throws {
    let src = try makeTestContext()
    let g = Firearm(); g.make = "Test"; src.insert(g)
    let a = FileAttachment(); a.kind = .photo; a.filename = "p.png"; a.setData(pngData(width: 800, height: 600))
    src.insert(a); a.firearm = g
    try src.save()
    let file = FileManager.default.temporaryDirectory.appending(path: "thumb-\(UUID().uuidString).armorybackup")
    _ = try BackupService.export(from: src, appVersion: "1.0.0", to: file)
    let dst = try makeTestContext()
    _ = try BackupService.restore(from: file, into: dst, appVersion: "1.0.0",
                                  safetyBackupDirectory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let restored = try #require(try dst.fetch(FetchDescriptor<FileAttachment>()).first)
    #expect(restored.thumbnail != nil)
    #expect(restored.byteCount == a.byteCount)
}

@MainActor @Test func backfillsSizesAndThumbnailsForOlderAttachments() throws {
    let ctx = try makeTestContext()
    let doc = FileAttachment(); doc.kind = .document; doc.data = Data("%PDF-1.4 old receipt".utf8)   // set the old way
    let photo = FileAttachment(); photo.kind = .photo; photo.data = pngData(width: 600, height: 400)
    ctx.insert(doc); ctx.insert(photo)
    try ctx.save()
    #expect(doc.byteCount == 0 && photo.thumbnail == nil)
    let fixed = try ArmoryStore.backfillAttachmentInfo(ctx)
    #expect(fixed == 2)
    #expect(doc.byteCount == 20)
    #expect(photo.thumbnail != nil)
    #expect(try ArmoryStore.backfillAttachmentInfo(ctx) == 0) // only once
}
