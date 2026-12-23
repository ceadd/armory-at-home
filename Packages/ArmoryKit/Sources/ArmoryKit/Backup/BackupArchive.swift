import AppleArchive
import Foundation
import System

/// Packs a directory into one LZFSE-compressed Apple Archive file, and back.
enum BackupArchive {
    /// Writes the archive to a temporary file, checks it with `verify`, copies it next to `file`, and only then
    /// swaps it in with one rename. If anything fails (even a full drive), an existing file at `file` is untouched.
    static func writeAtomically(directory: URL, to file: URL, verify: (URL) throws -> Void) throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appending(path: "ArmoryBackup-\(UUID().uuidString).armorybackup")
        // Hidden, on the same drive as `file`, so the final step is a rename and never a copy.
        let partial = file.deletingLastPathComponent().appending(path: ".ArmoryPartial-\(UUID().uuidString)")
        defer {
            try? fm.removeItem(at: temp)
            try? fm.removeItem(at: partial)
        }
        try write(directory: directory, to: temp)
        try fm.copyItem(at: temp, to: partial)
        try verify(partial)
        guard rename(partial.path, file.path) == 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)])
        }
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
