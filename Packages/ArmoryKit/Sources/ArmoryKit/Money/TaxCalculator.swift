import Foundation

public enum TaxCalculator {
    /// Converts the shelf price to the home currency, then applies each tax to the converted subtotal.
    /// Each tax line is rounded to cents on its own, like a receipt.
    public static func breakdown(
        shelfPrice: Decimal,
        currency: String,
        homeCurrency: String,
        exchangeRate: Decimal,
        taxes: [TaxComponent]
    ) throws -> CostBreakdown {
        guard shelfPrice >= 0 else { throw MoneyError.negativePrice }
        let isHome = currency.uppercased() == homeCurrency.uppercased()
        let rate: Decimal = isHome ? 1 : exchangeRate
        guard rate > 0 else { throw MoneyError.invalidExchangeRate }

        let subtotal = (shelfPrice * rate).roundedToCents()
        let lines = taxes.map { TaxLine(label: $0.label, rate: $0.rate, amount: (subtotal * $0.rate).roundedToCents()) }
        let total = lines.reduce(subtotal) { $0 + $1.amount }
        return CostBreakdown(
            shelfPrice: shelfPrice,
            currency: currency.uppercased(),
            exchangeRate: rate,
            subtotal: subtotal,
            taxLines: lines,
            total: total
        )
    }

    /// For when you know what you paid in total (tax included): works the tax out backwards.
    /// The total always matches what was entered; any rounding cent goes on the last tax line.
    public static func breakdown(
        totalPaid: Decimal,
        currency: String,
        homeCurrency: String,
        exchangeRate: Decimal,
        taxes: [TaxComponent]
    ) throws -> CostBreakdown {
        guard totalPaid >= 0 else { throw MoneyError.negativePrice }
        let isHome = currency.uppercased() == homeCurrency.uppercased()
        let rate: Decimal = isHome ? 1 : exchangeRate
        guard rate > 0 else { throw MoneyError.invalidExchangeRate }

        let totalRate = taxes.reduce(Decimal(1)) { $0 + $1.rate }
        let homeTotal = (totalPaid * rate).roundedToCents()
        let subtotal = (homeTotal / totalRate).roundedToCents()
        var lines = taxes.map { TaxLine(label: $0.label, rate: $0.rate, amount: (subtotal * $0.rate).roundedToCents()) }
        if !lines.isEmpty {
            let drift = homeTotal - subtotal - lines.reduce(Decimal(0)) { $0 + $1.amount }
            lines[lines.count - 1].amount += drift
        }
        return CostBreakdown(
            shelfPrice: (totalPaid / totalRate).roundedToCents(),
            currency: currency.uppercased(),
            exchangeRate: rate,
            subtotal: lines.isEmpty ? homeTotal : subtotal,
            taxLines: lines,
            total: homeTotal
        )
    }
}
