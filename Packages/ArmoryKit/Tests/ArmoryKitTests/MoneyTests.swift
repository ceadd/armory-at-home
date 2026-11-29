import Foundation
import Testing
@testable import ArmoryKit

private let gstPst = [TaxComponent(label: "GST", rate: d("0.05")), TaxComponent(label: "PST", rate: d("0.07"))]

@Test func bcGstPst() throws {
    let b = try TaxCalculator.breakdown(shelfPrice: d("79.96"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: gstPst)
    #expect(b.taxLines.map(\.amount) == [d("4.00"), d("5.60")])
    #expect(b.total == d("89.56"))
    #expect(b.taxTotal == d("9.60"))
}

@Test func roundsEachLineHalfUp() throws {
    let b = try TaxCalculator.breakdown(shelfPrice: d("108.93"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: gstPst)
    #expect(b.taxLines.map(\.amount) == [d("5.45"), d("7.63")])
    #expect(b.total == d("122.01"))
}

@Test func quebecQst() throws {
    let b = try TaxCalculator.breakdown(shelfPrice: 100, currency: "CAD", homeCurrency: "CAD", exchangeRate: 1,
        taxes: [TaxComponent(label: "GST", rate: d("0.05")), TaxComponent(label: "QST", rate: d("0.09975"))])
    #expect(b.taxLines.map(\.amount) == [d("5.00"), d("9.98")])
    #expect(b.total == d("114.98"))
}

@Test func usdConvertedThenTaxed() throws {
    let b = try TaxCalculator.breakdown(shelfPrice: d("39.99"), currency: "USD", homeCurrency: "CAD", exchangeRate: d("1.37"),
        taxes: [TaxComponent(label: "HST", rate: d("0.13"))])
    #expect(b.subtotal == d("54.79"))
    #expect(b.taxLines[0].amount == d("7.12"))
    #expect(b.total == d("61.91"))
    #expect(b.exchangeRate == d("1.37"))
    #expect(b.currency == "USD")
    #expect(b.shelfPrice == d("39.99"))
}

@Test func homeCurrencyIgnoresRate() throws {
    let b = try TaxCalculator.breakdown(shelfPrice: 10, currency: "CAD", homeCurrency: "CAD", exchangeRate: d("1.4"), taxes: [])
    #expect(b.total == 10)
    #expect(b.exchangeRate == 1)
}

@Test func invalidExchangeRate() {
    #expect(throws: MoneyError.invalidExchangeRate) {
        try TaxCalculator.breakdown(shelfPrice: 10, currency: "USD", homeCurrency: "CAD", exchangeRate: 0, taxes: [])
    }
}

@Test func negativePrice() {
    #expect(throws: MoneyError.negativePrice) {
        try TaxCalculator.breakdown(shelfPrice: -1, currency: "CAD", homeCurrency: "CAD", exchangeRate: 1, taxes: [])
    }
}

@Test(arguments: [
    ("79.96", "en_CA", "79.96"), ("$79.96", "en_CA", "79.96"), ("79,96", "fr_CA", "79.96"),
    ("1,234.50", "en_US", "1234.50"), (" 12 ", "en_CA", "12"), ("abc", "en_CA", ""), ("", "en_CA", ""), ("-5", "en_CA", "")
])
func parsesMoney(text: String, locale: String, expected: String) {
    let want: Decimal? = expected.isEmpty ? nil : d(expected)
    #expect(MoneyParser.parse(text, locale: Locale(identifier: locale)) == want)
}

@Test func roundedToCentsHalfUp() {
    #expect(d("0.125").roundedToCents() == d("0.13"))
    #expect(d("0.124").roundedToCents() == d("0.12"))
}

@Test func builtInPresetsIncludeProvinces() {
    let names = BuiltInTaxPresets.all.map(\.name)
    #expect(names.first == "No tax")
    #expect(BuiltInTaxPresets.all.first { $0.name.hasPrefix("British Columbia") }?.components.map(\.rate) == [d("0.05"), d("0.07")])
    #expect(BuiltInTaxPresets.all.first { $0.name.hasPrefix("Ontario") }?.components.map(\.rate) == [d("0.13")])
    #expect(BuiltInTaxPresets.all.first { $0.name.hasPrefix("Québec") }?.components.map(\.rate) == [d("0.05"), d("0.09975")])
}

@Test(arguments: [
    ("1,234.50", "fr_CA", "1234.50"), ("US$ 1,299.99", "fr_CA", "1299.99"), ("1.234,50", "en_US", "1234.50"),
    ("1.385", "fr_CA", "1.385"), ("9.975", "fr_CA", "9.975"), ("1,385", "fr_CA", "1.385"),
    ("1,234", "en_CA", "1234"), ("1,234,567.89", "en_US", "1234567.89"), ("1.385", "en_CA", "1.385"),
    ("CAD 79.96", "en_CA", "79.96"), ("79.96 $", "fr_CA", "79.96"), ("1 234,50", "fr_CA", "1234.50"),
    ("1e3", "en_CA", ""), ("\u{2212}5", "en_CA", ""), ("12abc", "en_CA", ""), ("1.2.3", "en_CA", ""),
    ("1,234.5,6", "en_US", ""), ("$", "en_CA", ""), (".", "en_CA", ""),
])
func parsesTrickyMoney(text: String, locale: String, expected: String) {
    let want: Decimal? = expected.isEmpty ? nil : d(expected)
    #expect(MoneyParser.parse(text, locale: Locale(identifier: locale)) == want)
}

// MARK: Entering the total actually paid (tax included)

@Test func totalPaidWorksTaxBackwards() throws {
    let b = try TaxCalculator.breakdown(totalPaid: d("1189.00"), currency: "CAD", homeCurrency: "CAD", exchangeRate: 1,
        taxes: [TaxComponent(label: "GST", rate: d("0.05")), TaxComponent(label: "PST", rate: d("0.07"))])
    #expect(b.total == d("1189.00"))
    #expect(b.subtotal == d("1061.61"))
    #expect(b.taxLines.map(\.amount) == [d("53.08"), d("74.31")])
}

@Test func totalPaidStaysExactAfterRounding() throws {
    let b = try TaxCalculator.breakdown(totalPaid: 100, currency: "CAD", homeCurrency: "CAD", exchangeRate: 1,
        taxes: [TaxComponent(label: "HST", rate: d("0.13"))])
    #expect(b.total == 100)                 // never off by a cent
    #expect(b.subtotal + b.taxTotal == 100)
    #expect(b.subtotal == d("88.50"))
}

@Test func totalPaidInUSDConverts() throws {
    let b = try TaxCalculator.breakdown(totalPaid: 100, currency: "USD", homeCurrency: "CAD", exchangeRate: d("1.40"), taxes: [])
    #expect(b.total == 140)
    #expect(b.shelfPrice == 100)
}
