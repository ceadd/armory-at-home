import Foundation

public enum MoneyParser {
    /// Anything above this is refused, so later sums and percentages can never overflow.
    public static let limit: Decimal = 1_000_000_000

    /// Parses what someone typed or pasted into a price or rate field
    /// ("$79.96", "79,96", "1,234.50", "1 234,50", "US$ 1,299.99").
    /// Returns nil for empty, negative, above `limit` or ambiguous-looking input. Never goes through Double.
    public static func parse(_ text: String, locale: Locale) -> Decimal? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        // Remove a currency symbol or code (at either end), then spaces used as grouping.
        let currency = #"(?i)^(?:(?:US|CA|C|A|NZ)?\$|USD|CAD|EUR|GBP|AUD|NZD|€|£|¥)\s*|\s*(?:(?:US|CA|C|A|NZ)?\$|USD|CAD|EUR|GBP|AUD|NZD|€|£|¥)$"#
        s = s.replacingOccurrences(of: currency, with: "", options: .regularExpression)
        s = s.filter { !" \u{00A0}\u{202F}'".contains($0) }

        // Only digits and . , may remain (rejects letters, minus signs, exponents).
        guard !s.isEmpty, s.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "." || $0 == "," }),
              s.contains(where: \.isNumber) else { return nil }

        let dots = s.filter { $0 == "." }.count
        let commas = s.filter { $0 == "," }.count
        let localeDecimal: Character = (locale.decimalSeparator ?? ".") == "," ? "," : "."

        var normalized: String
        if dots > 0 && commas > 0 {
            // Both present: the last one is the decimal point and must appear once, after all grouping marks.
            guard let last = s.last(where: { $0 == "." || $0 == "," }) else { return nil }
            let grouping: Character = last == "." ? "," : "."
            guard s.filter({ $0 == last }).count == 1,
                  let decIndex = s.lastIndex(of: last),
                  !s[decIndex...].contains(grouping),
                  validGrouping(String(s[..<decIndex]), separator: grouping) else { return nil }
            normalized = String(s[..<decIndex]).filter { $0 != grouping } + "." + s[s.index(after: decIndex)...]
        } else if dots + commas == 0 {
            normalized = s
        } else {
            let sep: Character = dots > 0 ? "." : ","
            let count = max(dots, commas)
            if count > 1 {
                // Repeated: must be thousands grouping ("1,234,567").
                guard validGrouping(s, separator: sep) else { return nil }
                normalized = s.filter { $0 != sep }
            } else {
                let idx = s.firstIndex(of: sep)!
                let digitsAfter = s.distance(from: idx, to: s.endIndex) - 1
                // "1,234" in an English locale is a thousand; anything else reads as a decimal.
                let isGrouping = sep != localeDecimal && digitsAfter == 3 && sep == groupingSeparator(for: locale)
                if isGrouping {
                    guard validGrouping(s, separator: sep) else { return nil }
                    normalized = s.filter { $0 != sep }
                } else {
                    normalized = s.replacingOccurrences(of: String(sep), with: ".")
                }
            }
        }

        if normalized.hasPrefix(".") { normalized = "0" + normalized }
        if normalized.hasSuffix(".") { normalized.removeLast() }
        guard !normalized.isEmpty, normalized.filter({ $0 == "." }).count <= 1,
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), value >= 0, value <= limit else { return nil }
        return value
    }

    /// The locale's thousands separator as typed on a keyboard ("," for English; space-like for French counts as none).
    private static func groupingSeparator(for locale: Locale) -> Character? {
        switch locale.groupingSeparator {
        case ",": ","
        case ".": "."
        default: nil
        }
    }

    /// "1,234,567" style: first group 1–3 digits, then groups of exactly 3.
    private static func validGrouping(_ s: String, separator: Character) -> Bool {
        let groups = s.split(separator: separator, omittingEmptySubsequences: false)
        guard let first = groups.first, (1...3).contains(first.count) else { return groups.count == 1 && !s.isEmpty }
        return groups.dropFirst().allSatisfy { $0.count == 3 }
    }
}
