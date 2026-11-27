import Foundation

/// Exact decimal from a string literal (never from a floating-point literal).
func d(_ s: String) -> Decimal { Decimal(string: s)! }

import SwiftData
@testable import ArmoryKit

/// Containers must outlive their contexts; tests keep them here.
@MainActor private var liveContainers: [ModelContainer] = []

@MainActor func makeTestContext() throws -> ModelContext {
    let container = try ArmoryStore.makeContainer(inMemory: true)
    liveContainers.append(container)
    return container.mainContext
}
