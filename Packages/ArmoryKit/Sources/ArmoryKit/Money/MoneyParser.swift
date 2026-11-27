import Foundation

public enum MoneyParser {
    /// Parses what someone typed into a price field ("$79.96", "79,96", "1,234.50").
    /// Returns nil for empty, unparseable or negative input. Never goes through Double.
    public static func parse(_ text: String, locale: Locale) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("-") else { return nil }

        let decimalSep = Character(locale.decimalSeparator ?? ".")
        let otherSep: Character = decimalSep == "." ? "," : "."
        let spaces: Set<Character> = [" ", "\u{00A0}", "\u{202F}", "'"]

        // Keep digits and separators; drop currency symbols and codes.
        var chars = trimmed.filter { $0.isASCII && $0.isNumber || $0 == "." || $0 == "," || spaces.contains($0) }
        chars.removeAll { spaces.contains($0) }
        guard !chars.isEmpty else { return nil }
        // Letters or other junk mixed in means it isn't a price.
        let junk = trimmed.filter { $0.isLetter }
        if !junk.isEmpty && junk.count > 3 { return nil }

        var normalized: String
        if chars.contains(decimalSep) {
            // Locale's own decimal separator present: the other one is grouping.
            normalized = String(chars.filter { $0 != otherSep })
            normalized = normalized.replacingOccurrences(of: String(decimalSep), with: ".")
        } else if chars.filter({ $0 == otherSep }).count == 1,
                  let idx = chars.lastIndex(of: otherSep),
                  (1...2).contains(chars.distance(from: idx, to: chars.endIndex) - 1) {
            // "79,96" typed in an English locale (or "79.96" in French): treat as decimal.
            normalized = chars.replacingOccurrences(of: String(otherSep), with: ".")
        } else {
            normalized = String(chars.filter { $0 != otherSep })
        }

        guard normalized.filter({ $0 == "." }).count <= 1,
              normalized.contains(where: \.isNumber),
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")),
              value >= 0 else { return nil }
        return value
    }
}
