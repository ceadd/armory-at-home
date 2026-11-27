import AppleArchive
import Foundation
import System

/// Packs a directory into one LZFSE-compressed Apple Archive file, and back.
enum BackupArchive {
    static func write(directory: URL, to file: URL) throws {
        try? FileManager.default.removeItem(at: file)
        guard let fileStream = ArchiveByteStream.fileStream(
            path: FilePath(file.path), mode: .writeOnly, options: [.create, .truncate],
            permissions: FilePermissions(rawValue: 0o644)) else {
            throw BackupError.corrupt("Couldn't create the backup file.")
        }
        defer { try? fileStream.close() }
        guard let compress = ArchiveByteStream.compressionStream(using: .lzfse, writingTo: fileStream) else {
            throw BackupError.corrupt("Couldn't start compression.")
        }
        defer { try? compress.close() }
        guard let encode = ArchiveStream.encodeStream(writingTo: compress) else {
            throw BackupError.corrupt("Couldn't start the archive.")
        }
        defer { try? encode.close() }
        guard let keys = ArchiveHeader.FieldKeySet("TYP,PAT,DAT,MOD,MTM") else {
            throw BackupError.corrupt("Couldn't configure the archive.")
        }
        try encode.writeDirectoryContents(archiveFrom: FilePath(directory.path), keySet: keys)
    }

    /// Extracts into `directory`. Entries with absolute paths or `..` are skipped.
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
            _ = try ArchiveStream.process(readingFrom: decode, writingTo: extract) { _, path, _ in
                let p = path.string
                if p.hasPrefix("/") || p.split(separator: "/").contains("..") { return .skip }
                if let only, !only.contains(p) { return .skip }
                return .ok
            }
        } catch {
            throw BackupError.notABackup
        }
    }
}
