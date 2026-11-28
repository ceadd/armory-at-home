import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

@MainActor @Test func demoLibraryShape() throws {
    let now = ISO8601DateFormatter().date(from: "2026-11-27T12:00:00Z")!
    let ctx = try makeTestContext()
    try ArmoryStore.seedTaxPresetsIfNeeded(ctx)
    try DemoLibrary.populate(ctx, now: now)
    let s = OverviewStats.compute(firearms: try ctx.fetch(FetchDescriptor<Firearm>()),
                                  calibers: try ctx.fetch(FetchDescriptor<Caliber>()), now: now)
    #expect(s.firearmCount == 7)
    #expect(s.calibers.count == 6)
    #expect(s.roundsOnHand == 3025)
    #expect(s.classificationCounts[.restricted] == 1)
    let below = s.attention.compactMap { if case let .belowTarget(_, name, _, _) = $0 { name } else { nil } }
    #expect(below == [".303 British", "9mm"])
    #expect(s.attention.contains { if case .missingReceipt(_, "Remington 870 Express") = $0 { true } else { false } })
    #expect(s.attention.filter { if case .staleValue = $0 { true } else { false } }.count == 2)
    #expect(try ctx.fetchCount(FetchDescriptor<RangeTrip>()) == 2)
    #expect(try ctx.fetchCount(FetchDescriptor<WishlistItem>()) == 3)
    #expect(try ctx.fetchCount(FetchDescriptor<GearItem>()) == 4)
}
