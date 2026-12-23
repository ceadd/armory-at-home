import Foundation

/// What the user typed for a price. Turns into a CostBreakdown with TaxCalculator.
public struct CostEntry: Equatable {
    public var priceText = ""
    public var currency = ""
    public var rateText = ""
    public var taxPresetID: UUID?
    /// The price typed is the total actually paid, tax included.
    public var taxIncluded = false
    /// The taxes a saved purchase was charged, when no preset matches them any more (the preset was edited or deleted).
    public var recordedTaxes: [TaxComponent]?
    /// Selected in the tax menu to mean `recordedTaxes`.
    public static let recordedTaxID = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!

    public func taxes(in presets: [TaxPreset]) -> [TaxComponent] {
        if taxPresetID == Self.recordedTaxID { return recordedTaxes ?? [] }
        return presets.first { $0.id == taxPresetID }?.components ?? []
    }

    public init(priceText: String = "", currency: String = "", rateText: String = "", taxPresetID: UUID? = nil,
                taxIncluded: Bool = false, recordedTaxes: [TaxComponent]? = nil) {
        self.priceText = priceText
        self.currency = currency
        self.rateText = rateText
        self.taxPresetID = taxPresetID
        self.taxIncluded = taxIncluded
        self.recordedTaxes = recordedTaxes
    }

    /// A number as the user would type it (their decimal separator, no grouping).
    private static func plain(_ value: Decimal) -> String { NSDecimalNumber(decimal: value).description(withLocale: Locale.current) }

    public struct Result {
        public var breakdown: CostBreakdown?
        public var priceError: String?
        public var rateError: String?
        public var isValid: Bool { priceError == nil && rateError == nil }
    }

    public static func from(_ cost: CostBreakdown?, home: String, defaultRate: String, defaultPresetID: UUID?, presets: [TaxPreset]) -> CostEntry {
        // A default that was deleted (or came from another Mac's backup) means no default.
        let validDefault = presets.contains { $0.id == defaultPresetID && !$0.components.isEmpty } ? defaultPresetID : nil
        guard let cost else {
            return CostEntry(priceText: "", currency: home, rateText: defaultRate, taxPresetID: validDefault)
        }
        let components = cost.taxLines.map { TaxComponent(label: $0.label, rate: $0.rate) }
        let match = components.isEmpty ? nil : presets.first { $0.components == components }?.id
        return CostEntry(priceText: plain(cost.shelfPrice), currency: cost.currency,
                         rateText: plain(cost.exchangeRate == 1 && cost.currency == home ? (MoneyParser.parse(defaultRate, locale: .current) ?? 1) : cost.exchangeRate),
                         taxPresetID: components.isEmpty ? nil : (match ?? recordedTaxID),
                         recordedTaxes: components.isEmpty || match != nil ? nil : components)
    }

    /// The before-tax price in the entry's own currency (what a wishlist stores).
    /// When the typed price already includes tax, the tax is worked out backwards first.
    public func shelfPrice(home: String, presets: [TaxPreset]) -> Decimal? {
        guard taxIncluded else { return MoneyParser.parse(priceText.trimmingCharacters(in: .whitespaces), locale: .current) }
        return evaluate(home: home, presets: presets).breakdown?.shelfPrice
    }

    public func evaluate(home: String, presets: [TaxPreset], required: Bool = false) -> Result {
        let trimmed = priceText.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return Result(breakdown: nil, priceError: required ? "Enter a price." : nil)
        }
        guard let price = MoneyParser.parse(trimmed, locale: .current) else {
            return Result(priceError: "Enter a price like 79.96.")
        }
        let isHome = currency.uppercased() == home.uppercased()
        var rate: Decimal = 1
        if !isHome {
            guard let r = MoneyParser.parse(rateText, locale: .current), r > 0 else {
                return Result(rateError: "Enter an exchange rate above 0.")
            }
            rate = r
        }
        let taxes = taxes(in: presets)
        do {
            let b = taxIncluded
                ? try TaxCalculator.breakdown(totalPaid: price, currency: currency, homeCurrency: home, exchangeRate: rate, taxes: taxes)
                : try TaxCalculator.breakdown(shelfPrice: price, currency: currency, homeCurrency: home, exchangeRate: rate, taxes: taxes)
            return Result(breakdown: b)
        } catch {
            return Result(priceError: "That price can't be used.")
        }
    }
}
