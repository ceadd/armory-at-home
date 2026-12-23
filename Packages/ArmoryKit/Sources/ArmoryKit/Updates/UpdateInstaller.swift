import Foundation

/// Pieces of installing a downloaded update in place: checks and the swap script.
public enum UpdateInstaller {
    public enum InstallError: Error, Equatable {
        case wrongApp, notNewer, unreadable
    }

    /// False for copies macOS runs from a temporary "translocated" path, from a disk image, or from a folder we can't write.
    public static func canReplace(bundleAt url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        if path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/") { return false }
        let parent = url.deletingLastPathComponent().path
        return FileManager.default.isWritableFile(atPath: parent) && FileManager.default.isWritableFile(atPath: path)
    }

    /// Updates are only downloaded over https from GitHub itself (not from look-alike names such as "evilgithub.com").
    public static func isTrustedDownload(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return ["github.com", "githubusercontent.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Makes sure a downloaded app is Armory At Home and newer than what's running.
    public static func checkBundle(_ bundle: URL, expectedID: String, newerThan current: SemanticVersion) throws {
        guard let data = try? Data(contentsOf: bundle.appending(path: "Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw InstallError.unreadable
        }
        guard info["CFBundleIdentifier"] as? String == expectedID else { throw InstallError.wrongApp }
        guard let v = (info["CFBundleShortVersionString"] as? String).flatMap(SemanticVersion.init), v > current else {
            throw InstallError.notNewer
        }
    }

    /// A shell script that waits for the app to quit, swaps in the new copy (restoring the old one on failure),
    /// removes the quarantine flag with `xattr -cr`, and reopens the app.
    /// It runs as a launchd job (`jobLabel`) so it survives the app quitting, and removes that job when done.
    public static func installScript(newApp: URL, target: URL, pid: Int32, jobLabel: String) -> String {
        let new = quote(newApp.path), dest = quote(target.path), backup = quote(target.path + ".previous")
        return """
        #!/bin/sh
        while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
        rm -rf \(backup)
        if mv \(dest) \(backup); then
          if ditto \(new) \(dest); then
            rm -rf \(backup)
          else
            rm -rf \(dest)
            mv \(backup) \(dest)
          fi
        fi
        /usr/bin/xattr -cr \(dest)
        /usr/bin/open \(dest)
        rm -rf "$(dirname \(new))"
        /bin/launchctl remove \(quote(jobLabel))

        """
    }

    /// A shell script that waits for the app to quit and opens it again. Runs as a launchd job like the installer.
    public static func relaunchScript(target: URL, pid: Int32, jobLabel: String) -> String {
        """
        #!/bin/sh
        while kill -0 \(pid) 2>/dev/null; do sleep 0.3; done
        /usr/bin/open \(quote(target.path))
        /bin/launchctl remove \(quote(jobLabel))

        """
    }

    /// Single-quotes a path for /bin/sh.
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
