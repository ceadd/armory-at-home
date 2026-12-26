import XCTest

/// Starts Armory At Home with sample data in a folder of its own, and drives it like a person would:
/// real clicks, real menus, real file panels.
@MainActor final class ArmoryApp {
    let app = XCUIApplication()
    /// The demo library. `Files` inside it holds two photos and a receipt to add.
    let folder = "/private/tmp/ArmoryUITest-\(UUID().uuidString.prefix(8))"
    var stallLog: String { folder + "-stalls.txt" }
    /// What the test was doing, so a failure says which steps led there.
    var doing = "opening the app"

    /// How many times each scenario repeats: `ARMORY_REPEATS=50 scripts/ui-tests.sh`.
    static var repeats: Int { Int(ProcessInfo.processInfo.environment["ARMORY_REPEATS"] ?? "") ?? 10 }

    init(_ extra: [String] = []) {
        // Without the first pair, macOS 27 takes the paths for files to open and doesn't show the main window.
        app.launchArguments = ["-NSTreatUnknownArgumentsAsOpen", "NO", "-demo", "-testPhotos", "-testFiles", "-demoFolder", folder, "-stallLog", stallLog] + extra
        app.launch()
        expect(app.windows["main"].firstMatch, "the main window", timeout: 20)
    }

    // MARK: Finding and clicking

    func expect(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        if element.waitForExistence(timeout: timeout) { return }
        XCTFail(app.state == .notRunning ? "The app quit unexpectedly while \(doing)" : "Couldn't find \(what) while \(doing)", file: file, line: line)
    }

    func click(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        expect(element, what, timeout: timeout, file: file, line: line)
        element.click()
    }

    func checkRunning(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNotEqual(app.state, .notRunning, "The app quit unexpectedly while \(doing)", file: file, line: line)
    }

    func waitUntilGone(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        if element.waitForNonExistence(timeout: timeout) { return }
        XCTFail("\(what) was still there after \(doing)", file: file, line: line)
    }

    /// A row in a list (not the title of the same record beside it).
    func row(_ s: String) -> XCUIElement {
        app.outlines.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", s, s)).firstMatch
    }

    func text(startingWith s: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", s, s)).firstMatch
    }

    func text(containing s: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", s, s)).firstMatch
    }

    var sheet: XCUIElement { app.sheets.firstMatch }
    func key(_ k: String, _ m: XCUIElement.KeyModifierFlags = .command) { app.typeKey(k, modifierFlags: m) }
    func press(_ k: XCUIKeyboardKey) { app.typeKey(k, modifierFlags: []) }

    func fill(_ field: XCUIElement, _ what: String, with s: String) {
        click(field, what)
        key("a")
        app.typeText(s)
    }

    func choose(_ popUp: XCUIElement, _ what: String, item: String) {
        click(popUp, what)
        click(app.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", item)).firstMatch, "“\(item)” in \(what)")
    }

    func menu(_ bar: String, _ item: String) {
        app.menuBars.menuBarItems[bar].click()
        click(app.menuBars.menuItems[item], "\(bar) › \(item)")
    }

    /// ⌘1 Overview, ⌘2 Firearms, ⌘3 Ammunition, ⌘4 Gear, ⌘5 Purchases, ⌘6 Range Trips, ⌘7 Wishlist.
    func go(_ n: Int, _ title: String) {
        key("\(n)")
        expect(app.windows.matching(NSPredicate(format: "title == %@", title)).firstMatch, title)
    }

    func more(_ item: String) {
        click(app.menuButtons.matching(NSPredicate(format: "title == 'More'")).firstMatch, "the More button")
        click(app.menuItems[item], item)
    }

    /// Scrolls the record on the right to its end or back to the top.
    func scrollDetail(down: Bool) {
        app.windows["main"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.7)).scroll(byDeltaX: 0, deltaY: down ? -3000 : 3000)
        usleep(500_000)
    }

    // MARK: File panels

    /// Types a path into an open or save panel's Go to Folder box.
    private func goTo(_ path: String) {
        key("g", [.command, .shift])
        usleep(400_000)
        app.typeText(path)
        usleep(300_000)
        press(.return)
        usleep(600_000)
    }

    func pick(_ name: String) {
        expect(app.descendants(matching: .any)["open-panel"].firstMatch, "the file panel")
        goTo("\(folder)/Files/\(name)")
        press(.return)
        waitUntilGone(app.descendants(matching: .any)["open-panel"].firstMatch, "The file panel")
    }

    func backUp(as name: String) {
        key("b", [.command, .shift])
        let panel = app.dialogs["save-panel"]
        expect(panel, "the save panel")
        goTo("\(folder)/Files")
        fill(panel.textFields["saveAsNameTextField"], "the file name", with: name)
        press(.return)
        expect(app.staticTexts.matching(NSPredicate(format: "value == 'Backup saved'")).firstMatch, "“Backup saved”", timeout: 60)
        press(.return)
        waitUntilGone(app.dialogs.firstMatch, "The backup message")
    }

    func restore(_ name: String) {
        menu("File", "Restore from Backup…")
        pick(name + ".armorybackup")
        click(app.dialogs.buttons["Restore"], "Restore in the confirmation")
        expect(app.staticTexts.matching(NSPredicate(format: "value == 'Library restored'")).firstMatch, "“Library restored”", timeout: 60)
        click(app.dialogs.buttons["OK"], "OK")
        waitUntilGone(app.dialogs.firstMatch, "The restore message")
        checkRunning()
    }

    // MARK: Ending

    /// Lines like "12.3 s: main thread stuck for 0.80 s".
    var stalls: [String] {
        ((try? String(contentsOfFile: stallLog, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    func finish(_ test: XCTestCase) {
        checkRunning()
        let report = XCTAttachment(string: stalls.joined(separator: "\n"))
        report.name = "Times the app froze"
        report.lifetime = .keepAlways
        test.add(report)
        print("STALLS \(test.name): \(stalls.count) \(stalls.joined(separator: " | "))")
        app.terminate()
    }
}
