import XCTest

/// Everyday jobs, over and over, to shake out crashes that only happen sometimes.
@MainActor final class StressTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testFirearmsWithPhotosAndReceipts() {
        let a = ArmoryApp()
        let app = a.app
        a.go(2, "Firearms")
        for i in 1...ArmoryApp.repeats {
            a.doing = "adding firearm \(i)"
            a.key("n")
            a.fill(a.sheet.textFields.matching(NSPredicate(format: "placeholderValue == 'e.g. Ruger'")).firstMatch, "Make", with: "Stress")
            a.fill(a.sheet.textFields.matching(NSPredicate(format: "placeholderValue == 'e.g. 10/22 Carbine'")).firstMatch, "Model", with: "Gun\(i)")
            a.click(a.sheet.switches.element(boundBy: 5), "the 9mm switch")
            a.click(a.sheet.buttons["Add Firearm"], "Add Firearm")
            a.waitUntilGone(a.sheet, "The form")
            a.click(a.row("Stress Gun\(i)"), "the new firearm")

            a.doing = "adding photos to firearm \(i)"
            a.click(app.buttons["Add Photos…"].firstMatch, "Add Photos…")
            a.pick("photo1.jpg")
            a.expect(app.buttons["Remove photo 1"].firstMatch, "the first photo")
            a.click(app.buttons["Add photos"].firstMatch, "Add photos")
            a.pick("photo2.jpg")
            a.expect(app.buttons["Remove photo 2"].firstMatch, "the second photo")

            a.doing = "adding a receipt to firearm \(i)"
            a.scrollDetail(down: true) // macOS 27 finds only what's in view
            a.click(app.buttons["Add receipts or documents"].firstMatch, "Add receipts or documents")
            a.pick("receipt.pdf")
            a.expect(app.buttons["Remove receipt.pdf"].firstMatch, "the receipt")
            a.scrollDetail(down: false)

            a.doing = "editing firearm \(i)"
            a.click(app.toolbars.buttons["Edit"].firstMatch, "Edit")
            a.fill(a.sheet.textFields.matching(NSPredicate(format: "placeholderValue == 'e.g. 10/22 Carbine'")).firstMatch, "Model", with: "Gun\(i) Edited")
            a.click(a.sheet.buttons["Save"], "Save")
            a.waitUntilGone(a.sheet, "The form")
            a.expect(a.row("Stress Gun\(i) Edited"), "the new name")

            if i % 2 == 0 {
                a.doing = "removing a photo and the receipt from firearm \(i)"
                a.click(app.buttons["Remove photo 1"].firstMatch, "Remove photo 1")
                a.click(a.sheet.buttons["Remove Photo"], "Remove Photo")
                a.waitUntilGone(app.buttons["Remove photo 2"].firstMatch, "The second photo")
                a.scrollDetail(down: true)
                a.click(app.buttons["Remove receipt.pdf"].firstMatch, "Remove receipt.pdf")
                a.click(a.sheet.buttons["Remove"], "Remove")
                a.waitUntilGone(app.buttons["Remove receipt.pdf"].firstMatch, "The receipt")
            }

            a.doing = "deleting firearm \(i)"
            a.more("Delete Firearm…")
            a.click(a.sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete'")).firstMatch, "Delete")
            a.waitUntilGone(a.row("Stress Gun\(i)"), "The deleted firearm")
        }
        a.finish(self)
    }

    func testRangeTrips() {
        let a = ArmoryApp()
        for i in 1...ArmoryApp.repeats {
            a.doing = "logging range trip \(i)"
            a.logTrip(at: "Stress range \(i)", ammo: nil)
            a.go(6, "Range Trips")
            a.click(a.row("Stress range \(i)"), "the new trip")
            a.expect(a.app.buttons["Delete Trip…"], "the trip's details")
            a.doing = "deleting range trip \(i)"
            a.deleteTrip()
            a.waitUntilGone(a.row("Stress range \(i)"), "The deleted trip")
        }
        a.finish(self)
    }

    func testDeletingAmmoATripUsed() {
        let a = ArmoryApp()
        for i in 1...ArmoryApp.repeats {
            a.doing = "buying ammo \(i) with a receipt"
            a.key("p", [.command, .shift])
            a.choose(a.sheet.popUpButtons.matching(NSPredicate(format: "value == 'Choose…'")).firstMatch, "Caliber", item: "9mm")
            a.fill(a.sheet.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'e.g. Federal'")).firstMatch, "Product", with: "Stress ammo \(i)")
            a.fill(a.sheet.textFields["Boxes"], "Boxes", with: "2") // so some is left: the list hides empty boxes
            a.fill(a.sheet.textFields["Shelf price (before tax)"], "Shelf price", with: "20")
            a.click(a.sheet.buttons["Attach Receipt…"], "Attach Receipt…")
            a.pick("receipt.pdf")
            a.click(a.sheet.buttons["Add to Inventory"], "Add to Inventory")
            a.waitUntilGone(a.sheet, "The form")

            a.doing = "logging a trip that used ammo \(i)"
            a.logTrip(at: "Stress range \(i)", ammo: "Stress ammo \(i)")

            a.doing = "deleting ammo \(i), which a trip used"
            a.go(3, "Ammunition")
            a.click(a.row("Stress ammo \(i)"), "the ammo")
            a.press(.delete)
            a.click(a.sheet.buttons["Delete"], "Delete")
            a.waitUntilGone(a.row("Stress ammo \(i)"), "The deleted ammo")

            a.doing = "opening, editing and deleting the trip that used deleted ammo \(i)"
            a.go(6, "Range Trips")
            a.click(a.row("Stress range \(i)"), "the trip")
            a.expect(a.text(containing: "a deleted purchase"), "“a deleted purchase”")
            a.click(a.app.buttons["Edit…"], "Edit…")
            a.click(a.sheet.buttons["Save Trip"], "Save Trip")
            a.waitUntilGone(a.sheet, "The form")
            a.deleteTrip()
            a.waitUntilGone(a.row("Stress range \(i)"), "The deleted trip")
        }
        a.finish(self)
    }

    func testBackUpAndRestoreWithSettingsOpen() {
        let a = ArmoryApp()
        a.key(",")
        for i in 1...ArmoryApp.repeats {
            // A different Settings page is showing each time.
            let page = ["Taxes", "Backups", "General", "Updates"][(i - 1) % 4]
            a.doing = "backing up with Settings › \(page) open (\(i))"
            a.click(a.settings.toolbars.buttons[page], page)
            if page == "Taxes" { a.click(a.settings.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Ontario'")).firstMatch, "Ontario") }
            a.backUp(as: "stress\(i)")
            a.doing = "restoring with Settings › \(page) open (\(i))"
            a.restore("stress\(i)")
            a.expect(a.settings, "Settings")
        }
        a.finish(self)
    }

    /// Photos as big as an iPhone takes (24 megapixels), three on every firearm.
    func testFullSizePhotos() {
        let a = ArmoryApp(["-testLargePhotos"])
        a.go(2, "Firearms")
        for i in 1...max(ArmoryApp.repeats / 3, 1) {
            for name in ["Browning Citori", "Lee-Enfield", "Remington 870", "Ruger 10/22", "Ruger American", "Tikka T3x", "Beretta 92FS"] {
                a.doing = "opening \(name), round \(i)"
                a.click(a.row(name), name)
                a.click(a.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Photo 2'")).firstMatch, "the second photo")
            }
            a.doing = "adding and removing a full-size photo, round \(i)"
            a.click(a.app.buttons["Add photos"].firstMatch, "Add photos")
            a.pick("photo1.jpg")
            a.click(a.app.buttons["Remove photo 4"].firstMatch, "Remove photo 4")
            a.click(a.sheet.buttons["Remove Photo"], "Remove Photo")
            a.waitUntilGone(a.app.buttons["Remove photo 4"].firstMatch, "The fourth photo")
            a.doing = "backing up and restoring full-size photos, round \(i)"
            a.backUp(as: "large\(i)")
            a.restore("large\(i)")
            a.go(2, "Firearms")
        }
        a.finish(self)
    }
}

extension ArmoryApp {
    var settings: XCUIElement { app.windows["com_apple_SwiftUI_Settings_window"] }

    func logTrip(at place: String, ammo: String?) {
        key("r", [.command, .shift])
        fill(sheet.textFields.matching(NSPredicate(format: "placeholderValue == 'Range or location'")).firstMatch, "Where", with: place)
        choose(sheet.popUpButtons["Firearm"], "Firearm", item: "Beretta 92FS")
        if let ammo { choose(sheet.popUpButtons.matching(NSPredicate(format: "value BEGINSWITH 'Choose which'")).firstMatch, "Ammo used", item: ammo) }
        click(sheet.buttons["Save Trip"], "Save Trip")
        waitUntilGone(sheet, "The form")
    }

    func deleteTrip() {
        click(app.buttons["Delete Trip…"], "Delete Trip…")
        click(sheet.buttons["Delete"], "Delete")
    }
}
