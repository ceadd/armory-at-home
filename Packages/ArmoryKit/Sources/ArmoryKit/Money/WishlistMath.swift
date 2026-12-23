import Foundation

public enum PriceComparison {
    /// How much `price` differs from `average`, in whole percent (0 when there's no average). Never overflows.
    public static func percentChange(from average: Decimal, to price: Decimal) -> Int {
        guard average > 0 else { return 0 }
        let pct = NSDecimalNumber(decimal: (price - average) / average * 100).doubleValue
        guard pct.isFinite else { return 0 }
        return Int(min(max(pct, -999_999), 999_999).rounded())
    }
}

/// The wishlist stores a price for each item; a purchase records what the whole order cost.
public enum WishlistMath {
    public static func orderPrice(each: Decimal, quantity: Int) -> Decimal {
        each * Decimal(max(quantity, 1))
    }

    public static func eachPrice(order: Decimal, quantity: Int) -> Decimal {
        (order / Decimal(max(quantity, 1))).roundedToCents()
    }
}
