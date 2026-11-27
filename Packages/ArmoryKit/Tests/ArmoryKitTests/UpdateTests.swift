import Foundation
import Testing
@testable import ArmoryKit

private func fixture(_ name: String) -> Data {
    let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
        ?? Bundle.module.url(forResource: name, withExtension: nil)!
    return try! Data(contentsOf: url)
}

private let checker = UpdateChecker { _ in fixture("release.json") }
private let now = Date(timeIntervalSince1970: 1_800_000_000)

@Test func versions() {
    #expect(SemanticVersion("v1.2.3")! < SemanticVersion("1.10.0")!)
    #expect(SemanticVersion("1.2") == SemanticVersion("1.2.0"))
    #expect(SemanticVersion("abc") == nil)
    #expect(SemanticVersion("1.2.3.4") == nil)
    #expect(SemanticVersion("v2.0.1")?.description == "2.0.1")
}

@Test func newerReleaseAvailable() async throws {
    let r = try await checker.check(currentVersion: "1.0.0")
    guard case let .available(v, notes, dmg, page) = r else { Issue.record("expected an update"); return }
    #expect(v.description == "1.1.0")
    #expect(notes.contains("Faster overview"))
    #expect(dmg?.lastPathComponent == "ArmoryAtHome-1.1.0.dmg")
    #expect(page.absoluteString.hasSuffix("/tag/v1.1.0"))
}

@Test func sameVersionUpToDate() async throws {
    #expect(try await checker.check(currentVersion: "1.1.0") == .upToDate)
}

@Test func newerLocalIsUpToDate() async throws {
    #expect(try await checker.check(currentVersion: "2.0.0") == .upToDate)
}

@Test func networkErrorMaps() async {
    let c = UpdateChecker { _ in throw URLError(.notConnectedToInternet) }
    await #expect(throws: UpdateError.network) { try await c.check(currentVersion: "1.0.0") }
}

@Test func garbageResponse() async {
    let c = UpdateChecker { _ in Data("<html>".utf8) }
    await #expect(throws: UpdateError.badResponse) { try await c.check(currentVersion: "1.0.0") }
}

@Test func badLocalVersion() async {
    await #expect(throws: UpdateError.invalidVersion) { try await checker.check(currentVersion: "dev") }
}

@Test func autoCheckThrottle() {
    #expect(UpdateChecker.shouldAutoCheck(enabled: true, last: nil, now: now))
    #expect(!UpdateChecker.shouldAutoCheck(enabled: true, last: now - 3600, now: now))
    #expect(UpdateChecker.shouldAutoCheck(enabled: true, last: now - 90000, now: now))
    #expect(!UpdateChecker.shouldAutoCheck(enabled: false, last: nil, now: now))
}
