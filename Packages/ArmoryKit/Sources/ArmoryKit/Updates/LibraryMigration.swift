import Foundation

/// Copies the library out of the old App Sandbox container (versions up to 1.0.3).
public enum LibraryMigration {
    public static let storeName = "ArmoryAtHome.store"
    /// Where SwiftData keeps large photos and documents.
    static let supportName = ".ArmoryAtHome_SUPPORT"

    /// The folder versions up to 1.0.3 kept their library in.
    public static var legacyDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appending(path: "Library/Containers/com.ceadd.ArmoryAtHome/Data/Library/Application Support")
    }

    /// Copies the library (store files, external photo data, safety backups) when `destination` has none yet.
    /// The original files are left where they are. Returns true when something was copied.
    /// If any copy fails, partial copies are removed and the error is thrown, so the next launch tries again.
    @discardableResult
    public static func copyLegacyLibrary(from legacy: URL, to destination: URL) throws -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacy.appending(path: storeName).path),
              !fm.fileExists(atPath: destination.appending(path: storeName).path) else { return false }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        var copies: [(URL, URL)] = []
        for name in try fm.contentsOfDirectory(atPath: legacy.path)
        where name.hasPrefix(storeName) || name == supportName {
            copies.append((legacy.appending(path: name), destination.appending(path: name)))
        }
        let legacyAppFolder = legacy.appending(path: "Armory At Home")
        if let inner = try? fm.contentsOfDirectory(atPath: legacyAppFolder.path) {
            for name in inner where !fm.fileExists(atPath: destination.appending(path: name).path) {
                copies.append((legacyAppFolder.appending(path: name), destination.appending(path: name)))
            }
        }

        var done: [URL] = []
        do {
            // The store goes last, so a half-finished copy never looks like a complete library.
            let ordered = copies.filter { $0.0.lastPathComponent != storeName } + copies.filter { $0.0.lastPathComponent == storeName }
            for (from, to) in ordered {
                try fm.copyItem(at: from, to: to)
                done.append(to)
            }
        } catch {
            for url in done { try? fm.removeItem(at: url) }
            throw error
        }
        return true
    }

    /// Size and modification time of the old library's store and write-ahead log.
    /// Changes when an older version of the app writes to it (opening alone only touches the -shm file).
    public static func fingerprint(of legacy: URL) -> String? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacy.appending(path: storeName).path) else { return nil }
        return [storeName, storeName + "-wal"].map { name -> String in
            let attrs = try? fm.attributesOfItem(atPath: legacy.appending(path: name).path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? -1
            let date = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(name):\(size):\(Int64(date * 1000))"
        }.joined(separator: "|")
    }

    /// Makes the old library the current one: the current files move into `destination/asideName`
    /// (kept, not deleted) and the old library is copied in. Returns the set-aside folder.
    /// If anything fails, the current library is put back where it was and the error is thrown.
    @discardableResult
    public static func replaceWithLegacy(from legacy: URL, to destination: URL, asideName: String) throws -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacy.appending(path: storeName).path) else { throw CocoaError(.fileNoSuchFile) }
        let aside = destination.appending(path: asideName)
        try fm.createDirectory(at: aside, withIntermediateDirectories: true)
        var moved: [String] = []
        do {
            for name in try fm.contentsOfDirectory(atPath: destination.path)
            where name.hasPrefix(storeName) || name == supportName {
                try fm.moveItem(at: destination.appending(path: name), to: aside.appending(path: name))
                moved.append(name)
            }
            guard try copyLegacyLibrary(from: legacy, to: destination) else { throw CocoaError(.fileNoSuchFile) }
        } catch {
            for name in moved.reversed() {
                try? fm.moveItem(at: aside.appending(path: name), to: destination.appending(path: name))
            }
            if (try? fm.contentsOfDirectory(atPath: aside.path))?.isEmpty == true { try? fm.removeItem(at: aside) }
            throw error
        }
        return aside
    }

    /// Renames a library that can't be opened, together with its photos and documents, so a new one can start.
    /// The renamed library still opens with all its files. If a rename fails, the others are undone.
    /// Returns the renamed store.
    @discardableResult
    public static func moveAside(in folder: URL, stamp: String) throws -> URL {
        let fm = FileManager.default
        let newBase = "ArmoryAtHome (unopened \(stamp))"
        var names = ["", "-shm", "-wal"].map { (storeName + $0, "\(newBase).store\($0)") }
        // SwiftData finds large files in a hidden folder named after the store.
        names.append((supportName, ".\(newBase)_SUPPORT"))
        var done: [(URL, URL)] = []
        do {
            for (old, new) in names {
                let from = folder.appending(path: old), to = folder.appending(path: new)
                guard fm.fileExists(atPath: from.path) else { continue }
                try fm.moveItem(at: from, to: to)
                done.append((from, to))
            }
        } catch {
            for (from, to) in done.reversed() { try? fm.moveItem(at: to, to: from) }
            throw error
        }
        return folder.appending(path: "\(newBase).store")
    }
}
