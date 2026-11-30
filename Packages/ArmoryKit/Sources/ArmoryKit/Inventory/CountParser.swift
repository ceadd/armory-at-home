import Foundation

/// Whole-number counts typed by the user (rounds, boxes, quantities).
/// Anything above `limit` is refused so later sums and products can never overflow.
public enum CountParser {
    public static let limit = 10_000_000

    /// A count from 0 to `limit`, allowing "," or spaces as thousands separators.
    public static func parse(_ text: String) -> Int? {
        let digits = text.trimmingCharacters(in: .whitespaces).filter { $0 != "," && $0 != " " && $0 != "\u{202F}" && $0 != "\u{00A0}" }
        guard !digits.isEmpty, digits.count <= 9, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(digits), n <= limit else {
            return nil
        }
        return n
    }

    /// `a × b` when both are above 0 and the result is at most `limit`.
    public static func product(_ a: Int, _ b: Int) -> Int? {
        guard a > 0, b > 0 else { return nil }
        let (p, overflow) = a.multipliedReportingOverflow(by: b)
        return overflow || p > limit ? nil : p
    }
}
