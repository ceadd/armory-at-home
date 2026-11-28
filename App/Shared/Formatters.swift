import ArmoryKit
import Foundation

enum Formatters {
    static func money(_ value: Decimal, currency: String) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(2)))
    }

    /// Whole-dollar style for big summary numbers ("$6,750").
    static func moneyShort(_ value: Decimal, currency: String) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }

    /// Cheap rounds (under 10¢) get a third decimal so .22 LR doesn't all read "$0.09".
    static func perRound(_ value: Decimal, currency: String) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(value < Decimal(string: "0.10")! ? 3 : 2)))
    }

    static func rounds(_ n: Int) -> String { n.formatted(.number) }

    static func signedMoney(_ value: Decimal, currency: String, short: Bool = false) -> String {
        let text = short ? moneyShort(abs(value), currency: currency) : money(abs(value), currency: currency)
        return value < 0 ? "−\(text)" : "+\(text)"
    }

    static func plainNumber(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).description(withLocale: Locale.current)
    }

    static func percent(_ rate: Decimal) -> String {
        (rate * 100).formatted(.number.precision(.fractionLength(0...3))) + "%"
    }
}

private func abs(_ d: Decimal) -> Decimal { d < 0 ? -d : d }
