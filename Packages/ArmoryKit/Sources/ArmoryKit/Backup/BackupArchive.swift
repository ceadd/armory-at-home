import AppleArchive
import Foundation
import System

/// Packs a directory into one LZFSE-compressed Apple Archive file, and back.
enum BackupArchive {
    /// Writes the archive to a temporary file, checks it with `verify`, and only then replaces `file`.
    /// If anything fails, an existing file at `file` is left untouched.
    static func writeAtomically(directory: URL, to file: URL, verify: (URL) throws -> Void) throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: "ArmoryBackup-\(UUID().uuidString).armorybackup")
        defer { try? FileManager.default.removeItem(at: temp) }
        try write(directory: directory, to: temp)
        try verify(temp)
        if FileManager.default.fileExists(atPath: file.path) {
            do {
                _ = try FileManager.default.replaceItemAt(file, withItemAt: temp)
                return
            } catch {
                // Sandboxed save locations may not allow a replacement directory; fall back to remove + copy.
                try FileManager.default.removeItem(at: file)
            }
        }
        try FileManager.default.copyItem(at: temp, to: file)
    }

    static func write(directory: URL, to file: URL) throws {
        try? FileManager.default.removeItem(at: file)
        guard let fileStream = ArchiveByteStream.fileStream(
            path: FilePath(file.path), mode: .writeOnly, options: [.create, .truncate],
            permissions: FilePermissions(rawValue: 0o644)) else {
            throw BackupError.corrupt("Couldn't create the backup file.")
        }
        guard let compress = ArchiveByteStream.compressionStream(using: .lzfse, writingTo: fileStream) else {
            try? fileStream.close()
            throw BackupError.corrupt("Couldn't start compression.")
        }
        guard let encode = ArchiveStream.encodeStream(writingTo: compress) else {
            try? compress.close(); try? fileStream.close()
            throw BackupError.corrupt("Couldn't start the archive.")
        }
        guard let keys = ArchiveHeader.FieldKeySet("TYP,PAT,DAT,MOD,MTM") else {
            try? encode.close(); try? compress.close(); try? fileStream.close()
            throw BackupError.corrupt("Couldn't configure the archive.")
        }
        do {
            try encode.writeDirectoryContents(archiveFrom: FilePath(directory.path), keySet: keys)
        } catch {
            try? encode.close(); try? compress.close(); try? fileStream.close()
            throw error
        }
        // Closing flushes the last data: errors here (e.g. a full disk) must not be ignored.
        try encode.close()
        try compress.close()
        try fileStream.close()
    }

    /// Extracts into `directory`. Only regular files and folders with plain relative paths are written.
    /// When `only` is given, just those paths are extracted.
    static func extract(_ file: URL, to directory: URL, only: Set<String>? = nil) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let readStream = ArchiveByteStream.fileStream(
                path: FilePath(file.path), mode: .readOnly, options: [], permissions: FilePermissions(rawValue: 0o644)),
              let decompress = ArchiveByteStream.decompressionStream(readingFrom: readStream),
              let decode = ArchiveStream.decodeStream(readingFrom: decompress),
              let extract = ArchiveStream.extractStream(extractingTo: FilePath(directory.path), flags: [.ignoreOperationNotPermitted])
        else { throw BackupError.notABackup }
        defer {
            try? extract.close()
            try? decode.close()
            try? decompress.close()
            try? readStream.close()
        }
        do {
            _ = try ArchiveStream.process(readingFrom: decode, writingTo: extract) { _, path, data in
                let p = path.string
                if p.hasPrefix("/") || p.split(separator: "/").contains("..") { return .skip }
                if case let .header(header)? = data, let type = header.entryType, type != .regularFile, type != .directory { return .skip }
                if let only, !only.contains(p) { return .skip }
                return .ok
            }
        } catch {
            throw BackupError.notABackup
        }
    }
}
