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

    /// Always to a tenth of a cent. At two decimals, rounds × the price on screen visibly disagrees
    /// with the trip total, which uses the exact figure.
    static func perRound(_ value: Decimal, currency: String) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(3)))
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
