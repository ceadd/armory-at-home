import Foundation
import Testing
@testable import ArmoryKit

@Suite struct CountParserTests {
    @Test func parsesPlainWholeNumbers() {
        #expect(CountParser.parse("50") == 50)
        #expect(CountParser.parse("  0 ") == 0)
        #expect(CountParser.parse("1,000") == 1000)
    }

    @Test func rejectsNegativeFractionsAndText() {
        #expect(CountParser.parse("-5") == nil)
        #expect(CountParser.parse("2.5") == nil)
        #expect(CountParser.parse("abc") == nil)
        #expect(CountParser.parse("") == nil)
    }

    @Test func rejectsNumbersTooLargeToBeReal() {
        #expect(CountParser.parse("99999999999999999999") == nil)
        #expect(CountParser.parse("\(Int.max)") == nil)
        #expect(CountParser.parse("\(CountParser.limit)") == CountParser.limit)
        #expect(CountParser.parse("\(CountParser.limit + 1)") == nil)
    }

    @Test func totalRoundsNeverOverflow() {
        #expect(CountParser.product(50, 20) == 1000)
        #expect(CountParser.product(CountParser.limit, CountParser.limit) == nil)
        #expect(CountParser.product(0, 20) == nil)
    }
}

@Suite struct RelaunchScriptTests {
    @Test func waitsForTheAppThenReopensAndRemovesItsJob() {
        let s = UpdateInstaller.relaunchScript(target: URL(fileURLWithPath: "/Applications/Armory At Home.app"), pid: 4242, jobLabel: "com.test.relaunch")
        #expect(s.contains("kill -0 4242"))
        #expect(s.contains("/usr/bin/open '/Applications/Armory At Home.app'"))
        #expect(s.hasSuffix("/bin/launchctl remove 'com.test.relaunch'\n"))
    }
}
