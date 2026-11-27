import Foundation
import SwiftData

@Model public final class StockAdjustment {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var lot: AmmoLot?
    public var delta: Int = 0
    public var reason: String = ""
    public var date: Date = Date.now

    public init() {}
}
