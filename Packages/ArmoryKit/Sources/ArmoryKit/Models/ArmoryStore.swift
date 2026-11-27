import Foundation
import SwiftData

public enum ArmoryStore {
    public static let models: [any PersistentModel.Type] = [
        Caliber.self, Firearm.self, AmmoLot.self, GearItem.self, RangeTrip.self, RangeTripEntry.self,
        LotDraw.self, StockAdjustment.self, WishlistItem.self, TaxPreset.self, FileAttachment.self,
    ]

    public static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let schema = Schema(models)
        let config = ModelConfiguration("ArmoryAtHome", schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// A library stored at a specific file (tests and tools).
    public static func makeContainer(url: URL) throws -> ModelContainer {
        let schema = Schema(models)
        let config = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Adds the built-in tax presets the first time the library is opened.
    @MainActor public static func seedTaxPresetsIfNeeded(_ context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<TaxPreset>()) == 0 else { return }
        for (index, builtIn) in BuiltInTaxPresets.all.enumerated() {
            let preset = TaxPreset()
            preset.name = builtIn.name
            preset.components = builtIn.components
            preset.isBuiltIn = true
            preset.sortOrder = index
            context.insert(preset)
        }
        try context.save()
    }
}
