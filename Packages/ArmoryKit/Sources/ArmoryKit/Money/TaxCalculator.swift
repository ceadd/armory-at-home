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
}
