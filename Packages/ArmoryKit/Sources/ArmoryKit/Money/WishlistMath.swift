import Foundation

/// The wishlist stores a price for each item; a purchase records what the whole order cost.
public enum WishlistMath {
    public static func orderPrice(each: Decimal, quantity: Int) -> Decimal {
        each * Decimal(max(quantity, 1))
    }

    public static func eachPrice(order: Decimal, quantity: Int) -> Decimal {
        (order / Decimal(max(quantity, 1))).roundedToCents()
    }
}
