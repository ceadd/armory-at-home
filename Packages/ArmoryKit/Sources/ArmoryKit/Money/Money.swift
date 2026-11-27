import Foundation

extension Decimal {
    /// Rounds to two decimal places, halves away from zero (receipt rounding).
    public func roundedToCents() -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, 2, .plain)
        return result
    }
}

/// One tax that applies to a purchase, e.g. GST at 5% (`rate` 0.05).
public struct TaxComponent: Codable, Hashable, Sendable {
    public var label: String
    public var rate: Decimal

    public init(label: String, rate: Decimal) {
        self.label = label
        self.rate = rate
    }
}

/// A tax as charged on a specific purchase.
public struct TaxLine: Codable, Hashable, Sendable {
    public var label: String
    public var rate: Decimal
    public var amount: Decimal

    public init(label: String, rate: Decimal, amount: Decimal) {
        self.label = label
        self.rate = rate
        self.amount = amount
    }
}

/// What a purchase cost, frozen at purchase time.
/// `subtotal`, tax amounts and `total` are in the home currency.
public struct CostBreakdown: Codable, Hashable, Sendable {
    public var shelfPrice: Decimal
    public var currency: String
    public var exchangeRate: Decimal
    public var subtotal: Decimal
    public var taxLines: [TaxLine]
    public var total: Decimal

    public var taxTotal: Decimal { taxLines.reduce(0) { $0 + $1.amount } }

    public init(shelfPrice: Decimal, currency: String, exchangeRate: Decimal, subtotal: Decimal, taxLines: [TaxLine], total: Decimal) {
        self.shelfPrice = shelfPrice
        self.currency = currency
        self.exchangeRate = exchangeRate
        self.subtotal = subtotal
        self.taxLines = taxLines
        self.total = total
    }

    /// A breakdown with no tax, in the home currency.
    public static func plain(_ amount: Decimal, currency: String) -> CostBreakdown {
        CostBreakdown(shelfPrice: amount, currency: currency, exchangeRate: 1, subtotal: amount, taxLines: [], total: amount)
    }
}

public enum MoneyError: Error, Equatable {
    case invalidExchangeRate
    case negativePrice
}
