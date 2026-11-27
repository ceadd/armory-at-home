import Foundation

enum SettingsKeys {
    static let homeCurrency = "homeCurrency"
    static let defaultExchangeRate = "defaultExchangeRate"
    static let defaultTaxPresetID = "defaultTaxPresetID"
    static let autoBackupEnabled = "autoBackupEnabled"
    static let autoBackupFrequency = "autoBackupFrequency"
    static let autoBackupKeep = "autoBackupKeep"
    static let autoBackupBookmark = "autoBackupBookmark"
    static let lastAutoBackup = "lastAutoBackup"
    static let autoCheckUpdates = "autoCheckUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
}

enum SettingsDefaults {
    static var homeCurrency: String { Locale.current.currency?.identifier ?? "CAD" }
    /// USD → home currency. Stored as a string so it stays exact.
    static var exchangeRate: String { homeCurrency == "USD" ? "1" : "1.40" }
}
