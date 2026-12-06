import Foundation
import SwiftData
import Testing
@testable import ArmoryKit

private func tmp() -> URL {
    let u = FileManager.default.temporaryDirectory.appending(path: "armory-mig-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

// MARK: Moving the library out of the old sandbox folder

@Test func copiesLegacyLibraryFiles() throws {
    let legacy = tmp(), dest = tmp().appending(path: "Armory At Home")
    for name in ["ArmoryAtHome.store", "ArmoryAtHome.store-shm", "ArmoryAtHome.store-wal"] {
        try Data(name.utf8).write(to: legacy.appending(path: name))
    }
    let support = legacy.appending(path: ".ArmoryAtHome_SUPPORT/_EXTERNAL_DATA")
    try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    try Data("blob".utf8).write(to: support.appending(path: "ABC"))
    let safety = legacy.appending(path: "Armory At Home/Safety Backups")
    try FileManager.default.createDirectory(at: safety, withIntermediateDirectories: true)
    try Data("s".utf8).write(to: safety.appending(path: "Before restore x.armorybackup"))
    try Data("other app".utf8).write(to: legacy.appending(path: "Unrelated.plist"))

    #expect(try LibraryMigration.copyLegacyLibrary(from: legacy, to: dest))
    #expect(try Data(contentsOf: dest.appending(path: "ArmoryAtHome.store-wal")) == Data("ArmoryAtHome.store-wal".utf8))
    #expect(FileManager.default.fileExists(atPath: dest.appending(path: ".ArmoryAtHome_SUPPORT/_EXTERNAL_DATA/ABC").path))
    #expect(FileManager.default.fileExists(atPath: dest.appending(path: "Safety Backups/Before restore x.armorybackup").path))
    #expect(!FileManager.default.fileExists(atPath: dest.appending(path: "Unrelated.plist").path))
    #expect(FileManager.default.fileExists(atPath: legacy.appending(path: "ArmoryAtHome.store").path)) // original kept
}

@Test func neverOverwritesAnExistingLibrary() throws {
    let legacy = tmp(), dest = tmp()
    try Data("old".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store"))
    try Data("new".utf8).write(to: dest.appending(path: "ArmoryAtHome.store"))
    #expect(try LibraryMigration.copyLegacyLibrary(from: legacy, to: dest) == false)
    #expect(try Data(contentsOf: dest.appending(path: "ArmoryAtHome.store")) == Data("new".utf8))
}

@Test func nothingToCopy() throws {
    #expect(try LibraryMigration.copyLegacyLibrary(from: tmp(), to: tmp()) == false)
}

@MainActor @Test func copiedLibraryOpensWithEverything() throws {
    let legacy = tmp(), dest = tmp()
    let photo = Data((0..<300_000).map { UInt8($0 % 251) })   // big enough for external storage
    do {
        let c = try ArmoryStore.makeContainer(url: legacy.appending(path: "ArmoryAtHome.store"))
        let ctx = c.mainContext
        let g = Firearm(); g.make = "Tikka"; g.serialNumber = "SN-1"; ctx.insert(g)
        let a = FileAttachment(); a.kind = .photo; a.setData(photo); ctx.insert(a); a.firearm = g
        try ctx.save()
    }
    #expect(try LibraryMigration.copyLegacyLibrary(from: legacy, to: dest))
    let c = try ArmoryStore.makeContainer(url: dest.appending(path: "ArmoryAtHome.store"))
    let guns = try c.mainContext.fetch(FetchDescriptor<Firearm>())
    #expect(guns.map(\.serialNumber) == ["SN-1"])
    #expect(guns.first?.photos.first?.data == photo)
}

// MARK: Installing an update

@Test func installScriptSwapsClearsQuarantineAndRelaunches() {
    let script = UpdateInstaller.installScript(newApp: URL(fileURLWithPath: "/tmp/stage/Armory At Home.app"),
                                               target: URL(fileURLWithPath: "/Applications/Armory At Home.app"), pid: 4242,
                                               jobLabel: "com.ceadd.ArmoryAtHome.updater.test")
    #expect(script.contains("kill -0 4242"))
    #expect(script.hasSuffix("/bin/launchctl remove 'com.ceadd.ArmoryAtHome.updater.test'\n"))
    #expect(script.contains("/usr/bin/xattr -cr '/Applications/Armory At Home.app'"))
    #expect(script.contains("ditto '/tmp/stage/Armory At Home.app' '/Applications/Armory At Home.app'"))
    #expect(script.contains("/usr/bin/open '/Applications/Armory At Home.app'"))
}

@Test func installScriptQuotesTrickyPaths() {
    let script = UpdateInstaller.installScript(newApp: URL(fileURLWithPath: "/tmp/a'b/New.app"),
                                               target: URL(fileURLWithPath: "/Users/x/Someone's Apps/Armory At Home.app"), pid: 1, jobLabel: "x")
    #expect(script.contains(#"'/Users/x/Someone'\''s Apps/Armory At Home.app'"#))
    #expect(!script.contains("$(") || script.contains("dirname"))
}

@Test func cannotInstallOverTranslocatedOrDiskImageCopies() {
    #expect(UpdateInstaller.canReplace(bundleAt: URL(fileURLWithPath: "/private/var/folders/xy/T/AppTranslocation/ABC/d/Armory At Home.app")) == false)
    #expect(UpdateInstaller.canReplace(bundleAt: URL(fileURLWithPath: "/Volumes/Armory At Home/Armory At Home.app")) == false)
    let dir = tmp()
    let app = dir.appending(path: "Armory At Home.app")
    try? FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    #expect(UpdateInstaller.canReplace(bundleAt: app))
}

@Test func validatesTheDownloadedApp() throws {
    let dir = tmp()
    let app = dir.appending(path: "Armory At Home.app/Contents")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    func plist(_ id: String, _ version: String) throws {
        let d: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: d, format: .xml, options: 0).write(to: app.appending(path: "Info.plist"))
    }
    let bundle = dir.appending(path: "Armory At Home.app")
    try plist("com.evil.App", "9.0.0")
    #expect(throws: UpdateInstaller.InstallError.wrongApp) {
        try UpdateInstaller.checkBundle(bundle, expectedID: "com.ceadd.ArmoryAtHome", newerThan: SemanticVersion("1.0.3")!)
    }
    try plist("com.ceadd.ArmoryAtHome", "1.0.3")
    #expect(throws: UpdateInstaller.InstallError.notNewer) {
        try UpdateInstaller.checkBundle(bundle, expectedID: "com.ceadd.ArmoryAtHome", newerThan: SemanticVersion("1.0.3")!)
    }
    try plist("com.ceadd.ArmoryAtHome", "1.0.4")
    try UpdateInstaller.checkBundle(bundle, expectedID: "com.ceadd.ArmoryAtHome", newerThan: SemanticVersion("1.0.3")!)
}

@Test func installScriptReallySwapsAndClearsQuarantine() throws {
    let dir = tmp()
    let target = dir.appending(path: "Apps/Fake Armory.app")
    let staged = dir.appending(path: "stage/Fake Armory.app")
    for (app, text) in [(target, "old"), (staged, "new")] {
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: app.appending(path: "Contents/marker"))
    }
    let q = Process()
    q.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
    q.arguments = ["-w", "com.apple.quarantine", "0081;00000000;Test;", staged.appending(path: "Contents/marker").path]
    try q.run(); q.waitUntilExit()

    let script = dir.appending(path: "install.sh")
    try UpdateInstaller.installScript(newApp: staged, target: target, pid: 999_999, jobLabel: "com.ceadd.ArmoryAtHome.updater.unittest").write(to: script, atomically: true, encoding: .utf8)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = [script.path]
    p.standardError = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()

    #expect(try String(contentsOf: target.appending(path: "Contents/marker"), encoding: .utf8) == "new")
    #expect(!FileManager.default.fileExists(atPath: target.path + ".previous"))
    let check = Process()
    check.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
    check.arguments = ["-p", "com.apple.quarantine", target.appending(path: "Contents/marker").path]
    check.standardError = FileHandle.nullDevice
    check.standardOutput = FileHandle.nullDevice
    try check.run(); check.waitUntilExit()
    #expect(check.terminationStatus != 0) // attribute is gone
}

// MARK: Safeguard: the old library changed after the move

@Test func fingerprintChangesWhenOldLibraryIsUsed() throws {
    let legacy = tmp()
    #expect(LibraryMigration.fingerprint(of: legacy) == nil)
    try Data("store".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store"))
    try Data("wal".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store-wal"))
    let before = try #require(LibraryMigration.fingerprint(of: legacy))
    try Data("store".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store-shm")) // just reading: no change
    #expect(LibraryMigration.fingerprint(of: legacy) == before)
    try Data("wal plus a new photo".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store-wal"))
    #expect(LibraryMigration.fingerprint(of: legacy) != before)
}

@Test func switchingToTheOldLibraryKeepsTheCurrentOneAside() throws {
    let legacy = tmp(), dest = tmp()
    try Data("old with photos".utf8).write(to: legacy.appending(path: "ArmoryAtHome.store"))
    try FileManager.default.createDirectory(at: legacy.appending(path: ".ArmoryAtHome_SUPPORT"), withIntermediateDirectories: true)
    try Data("photo".utf8).write(to: legacy.appending(path: ".ArmoryAtHome_SUPPORT/p"))
    try Data("current".utf8).write(to: dest.appending(path: "ArmoryAtHome.store"))
    try Data("current wal".utf8).write(to: dest.appending(path: "ArmoryAtHome.store-wal"))
    let aside = try LibraryMigration.replaceWithLegacy(from: legacy, to: dest, asideName: "Set aside test")
    #expect(try String(contentsOf: dest.appending(path: "ArmoryAtHome.store"), encoding: .utf8) == "old with photos")
    #expect(FileManager.default.fileExists(atPath: dest.appending(path: ".ArmoryAtHome_SUPPORT/p").path))
    #expect(!FileManager.default.fileExists(atPath: dest.appending(path: "ArmoryAtHome.store-wal").path)) // old wal not mixed in
    #expect(try String(contentsOf: aside.appending(path: "ArmoryAtHome.store"), encoding: .utf8) == "current")
    #expect(try String(contentsOf: aside.appending(path: "ArmoryAtHome.store-wal"), encoding: .utf8) == "current wal")
    #expect(FileManager.default.fileExists(atPath: legacy.appending(path: "ArmoryAtHome.store").path)) // source kept
}
