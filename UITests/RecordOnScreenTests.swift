import XCTest

/// What happens to a screen or form when the record it's showing is deleted, or replaced by a restore.
@MainActor final class RecordOnScreenTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// Restore while each kind of record is open in the main window.
    func testRestoreWhileARecordIsOpen() {
        let a = ArmoryApp()
        a.backUp(as: "open")
        let screens = [(1, "Overview", ""), (2, "Firearms", "Beretta 92FS"), (3, "Ammunition", "Federal American Eagle"), (4, "Gear", "Factory magazines"),
                       (5, "Purchases", ""), (6, "Range Trips", ""), (7, "Wishlist", "")]
        for (n, title, row) in screens {
            a.doing = "restoring with a record open in \(title)"
            a.go(n, title)
            if !row.isEmpty { a.click(a.row(row), row) }
            if title == "Range Trips" { a.click(a.row("Valley Rod & Gun Club"), "a trip") }
            usleep(500_000)
            a.restore("open")
        }
        a.doing = "restoring with a caliber open"
        a.click(a.row("9mm"), "9mm in the sidebar")
        a.restore("open")
        a.doing = "looking at the restored records"
        a.go(2, "Firearms")
        a.click(a.row("Beretta 92FS"), "Beretta 92FS")
        a.expect(a.app.buttons["Remove photo 3"].firstMatch, "the restored photos")
        a.finish(self)
    }

    /// Settings shows a tax preset; a restore brings back an older version of it. The older version must win.
    func testRestoredTaxPresetIsNotOverwrittenBySettings() {
        let a = ArmoryApp()
        a.backUp(as: "tax")
        a.doing = "changing Ontario's tax to 25% in Settings"
        a.key(",")
        a.click(a.settings.toolbars.buttons["Taxes"], "Taxes")
        a.click(a.preset("Ontario"), "Ontario")
        let rate = a.settings.textFields.matching(NSPredicate(format: "value == '13'")).firstMatch
        a.fill(rate, "the rate", with: "25")
        a.press(.return)
        a.expect(a.preset("HST 25%"), "HST 25%")
        a.doing = "restoring the backup, which has Ontario at 13%"
        a.restore("tax")
        a.expect(a.preset("HST 13%"), "HST 13% after the restore")
        a.doing = "choosing another preset after the restore"
        a.click(a.settings.toolbars.buttons["Taxes"], "Taxes")
        a.click(a.preset("Alberta"), "Alberta")
        sleep(1)
        XCTAssertFalse(a.preset("HST 25%").exists,
                      "The restore brought Ontario back at 13%, but Settings wrote its old 25% over it")
        a.finish(self)
    }

    /// Restore Defaults puts a changed tax rate back. It must stay back.
    func testRestoreDefaultsIsNotUndoneBySettings() {
        let a = ArmoryApp()
        a.doing = "changing Ontario's tax to 25% in Settings"
        a.key(",")
        a.click(a.settings.toolbars.buttons["Taxes"], "Taxes")
        a.click(a.preset("Ontario"), "Ontario")
        a.fill(a.settings.textFields.matching(NSPredicate(format: "value == '13'")).firstMatch, "the rate", with: "25")
        a.press(.return)
        a.expect(a.preset("HST 25%"), "HST 25%")
        a.doing = "pressing Restore Defaults"
        a.click(a.settings.buttons["Restore Defaults"], "Restore Defaults")
        a.expect(a.preset("HST 13%"), "HST 13%")
        a.doing = "choosing another preset"
        a.click(a.preset("Alberta"), "Alberta")
        sleep(1)
        a.doing = "typing a rate, then pressing Restore Defaults without Return"
        a.click(a.preset("Ontario"), "Ontario")
        a.fill(a.settings.textFields.matching(NSPredicate(format: "value == '13'")).firstMatch, "the rate", with: "25")
        a.click(a.settings.buttons["Restore Defaults"], "Restore Defaults")
        a.click(a.preset("Alberta"), "Alberta")
        sleep(1)
        XCTAssertFalse(a.preset("HST 25%").exists, "Restore Defaults put Ontario back to 13%, then Settings wrote the old 25% over it")
        a.finish(self)
    }

    /// The update window appears (it checks by itself after opening) while a form is being filled in.
    func testUpdateWindowKeepsAHalfFilledForm() {
        let a = ArmoryApp(["-testUpdateAfter", "12"])
        a.go(2, "Firearms")
        a.key("n")
        let make = a.sheet.textFields.matching(NSPredicate(format: "placeholderValue == 'e.g. Ruger'")).firstMatch
        a.fill(make, "Make", with: "Half typed")
        a.doing = "an update window arriving while a form is open"
        sleep(12)
        XCTAssertTrue(a.app.textFields.matching(NSPredicate(format: "value == 'Half typed'")).firstMatch.exists, "The form and what was typed in it are gone")
        print("UPDATE WINDOW \(a.text(containing: "99.0.0").exists ? "SHOWN" : "NOT SHOWN") with the form open")
        a.click(a.sheet.buttons["Cancel"], "Cancel")
        sleep(2)
        print("UPDATE WINDOW \(a.text(containing: "99.0.0").exists ? "SHOWN" : "NOT SHOWN") after the form closed")
        a.finish(self)
    }

    /// Restoring is refused while Mark as Sold is open, and the form still works afterwards.
    func testRestoreWhileMarkingAsSold() {
        let a = ArmoryApp()
        a.go(2, "Firearms")
        a.click(a.row("Beretta 92FS"), "Beretta 92FS")
        a.more("Mark as Sold…")
        a.expect(a.sheet.buttons["Mark as Sold"], "the form")
        a.doing = "restoring with Mark as Sold open"
        a.expectRestoreRefused()
        a.doing = "saving Mark as Sold afterwards"
        a.save("Mark as Sold")
        a.waitUntilGone(a.row("Beretta 92FS"), "The sold firearm")
        a.finish(self)
    }

    /// The same with Edit Price Paid.
    func testRestoreWhileEditingThePrice() {
        let a = ArmoryApp()
        a.go(2, "Firearms")
        a.click(a.row("Beretta 92FS"), "Beretta 92FS")
        a.click(a.app.buttons["Edit Price Paid…"], "Edit Price Paid…")
        a.expect(a.sheet.buttons["Save"], "the form")
        a.doing = "restoring with Edit Price Paid open"
        a.expectRestoreRefused()
        a.doing = "saving Edit Price Paid afterwards"
        a.save("Save")
        a.go(2, "Firearms")
        a.finish(self)
    }

    /// Restoring is refused while a Delete confirmation is open, and Delete still works afterwards.
    func testRestoreWhileConfirmingADelete() {
        let a = ArmoryApp()
        a.go(2, "Firearms")
        a.click(a.row("Beretta 92FS"), "Beretta 92FS")
        a.more("Delete Firearm…")
        a.expect(a.sheet.buttons["Delete"], "the confirmation")
        a.doing = "restoring with a delete confirmation open"
        a.expectRestoreRefused()
        a.doing = "pressing Delete afterwards"
        a.save("Delete")
        a.go(2, "Firearms")
        a.finish(self)
    }

    /// The Delete key in each list asks before deleting.
    func testDeleteKeyInLists() {
        continueAfterFailure = true
        let a = ArmoryApp()
        for (n, title, row) in [(2, "Firearms", "Beretta 92FS"), (3, "Ammunition", "Federal American Eagle"), (4, "Gear", "Factory magazines"), (6, "Range Trips", "Valley Rod")] {
            a.go(n, title)
            a.click(a.row(row), row)
            usleep(300_000)
            a.press(.delete)
            XCTAssertTrue(a.sheet.waitForExistence(timeout: 2), "The Delete key did nothing in \(title)")
            if a.sheet.exists { a.press(.escape); a.waitUntilGone(a.sheet, "The confirmation") }
        }
        a.finish(self)
    }
}

extension ArmoryApp {
    /// A name or rate in Settings' list of tax presets.
    func preset(_ s: String) -> XCUIElement {
        settings.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", s)).firstMatch
    }

    /// Restore from Backup explains that a form is open, and leaves it as it was.
    func expectRestoreRefused(file: StaticString = #filePath, line: UInt = #line) {
        menu("File", "Restore from Backup…")
        expect(app.staticTexts.matching(NSPredicate(format: "value == \"Finish what's open first\"")).firstMatch, "the message that a form is open", file: file, line: line)
        click(app.dialogs.buttons["OK"], "OK")
        expect(sheet, "the form that was open", file: file, line: line)
    }

    func save(_ button: String) {
        click(sheet.buttons[button], button)
        waitUntilGone(sheet, "The form")
        checkRunning()
    }
}
