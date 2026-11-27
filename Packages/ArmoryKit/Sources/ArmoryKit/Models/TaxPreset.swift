import Foundation
import SwiftData

@Model public final class TaxPreset {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var name: String = ""
    public var components: [TaxComponent] = []
    public var isBuiltIn: Bool = false
    public var sortOrder: Int = 0

    public init() {}

    public var totalRate: Decimal { components.reduce(0) { $0 + $1.rate } }
}
