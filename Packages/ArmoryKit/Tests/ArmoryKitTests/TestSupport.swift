import Foundation

/// Exact decimal from a string literal (never from a floating-point literal).
func d(_ s: String) -> Decimal { Decimal(string: s)! }
