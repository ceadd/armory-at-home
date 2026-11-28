import Foundation

public enum BackupFrequency: String, CaseIterable, Sendable, Identifiable {
    case daily, weekly
    public var id: String { rawValue }
    public var displayName: String { self == .daily ? "Daily" : "Weekly" }
    var interval: TimeInterval { self == .daily ? 86400 : 7 * 86400 }
}

public enum AutoBackupPolicy {
    static let prefix = "Armory Backup "

    public static func isDue(last: Date?, frequency: BackupFrequency, now: Date) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= frequency.interval
    }

    /// "Armory Backup 2026-11-27 0930.armorybackup" — sorts by date when sorted by name.
    public static func fileName(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd HHmm"
        return "\(prefix)\(f.string(from: date)).\(BackupService.fileExtension)"
    }

    /// Default name for a backup made with File › Back Up… (never pruned automatically).
    public static func manualFileName(for date: Date) -> String {
        fileName(for: date).replacingOccurrences(of: prefix, with: "Armory At Home Backup ")
    }

    /// Deletes the oldest automatic backups beyond `keep`. Other files are left alone.
    @discardableResult
    public static func prune(directory: URL, keep: Int) throws -> [URL] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix(prefix) && $0.hasSuffix(".\(BackupService.fileExtension)") }
            .sorted()
        guard names.count > keep else { return [] }
        let doomed = names.prefix(names.count - max(keep, 0)).map { directory.appending(path: $0) }
        for url in doomed { try FileManager.default.removeItem(at: url) }
        return doomed
    }

    /// Keeps the newest `keep` safety copies made before restores.
    @discardableResult
    public static func pruneSafetyBackups(directory: URL, keep: Int) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("Before restore ") && $0.hasSuffix(".\(BackupService.fileExtension)") }
            .sorted()
        guard names.count > keep else { return [] }
        let doomed = names.prefix(names.count - max(keep, 0)).map { directory.appending(path: $0) }
        for url in doomed { try FileManager.default.removeItem(at: url) }
        return doomed
    }
}
