import SwiftData

extension PersistentModel {
    /// True once the record was deleted, or replaced by a restore. Reading some of its fields then stops the app,
    /// so a screen that holds a record checks this first.
    public var isGone: Bool { isDeleted || modelContext == nil }
}
