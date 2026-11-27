import Testing
@testable import ArmoryKit

@Test func packageLoads() {
    #expect(!ArmoryKit.version.isEmpty)
}
