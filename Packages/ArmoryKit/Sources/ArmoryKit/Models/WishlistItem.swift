import Foundation
import SwiftData

@Model public final class WishlistItem {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var name: String = ""
    public var kindRaw: String = WishlistKind.ammo.rawValue
    public var price: Decimal = 0
    public var currency: String = "CAD"
    public var exchangeRate: Decimal = 1
    public var taxPresetID: UUID?
    public var quantity: Int = 1
    public var url: String = ""
    public var notes: String = ""

    public init() {}

    public var kind: WishlistKind {
        get { WishlistKind(rawValue: kindRaw) ?? .gear }
        set { kindRaw = newValue.rawValue }
    }
}
