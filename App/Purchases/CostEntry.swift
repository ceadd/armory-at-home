import ArmoryKit
import SwiftData
import SwiftUI

/// What the user typed for a price. Turns into a CostBreakdown with TaxCalculator.
struct CostEntry: Equatable {
    var priceText = ""
    var currency = ""
    var rateText = ""
    var taxPresetID: UUID?
    /// The price typed is the total actually paid, tax included.
    var taxIncluded = false

    struct Result {
        var breakdown: CostBreakdown?
        var priceError: String?
        var rateError: String?
        var isValid: Bool { priceError == nil && rateError == nil }
    }

    static func from(_ cost: CostBreakdown?, home: String, defaultRate: String, defaultPresetID: UUID?, presets: [TaxPreset]) -> CostEntry {
        // A default that was deleted (or came from another Mac's backup) means no default.
        let validDefault = presets.contains { $0.id == defaultPresetID && !$0.components.isEmpty } ? defaultPresetID : nil
        guard let cost else {
            return CostEntry(priceText: "", currency: home, rateText: defaultRate, taxPresetID: validDefault)
        }
        let components = cost.taxLines.map { TaxComponent(label: $0.label, rate: $0.rate) }
        let match = components.isEmpty ? nil : presets.first { $0.components == components }?.id
        return CostEntry(priceText: Formatters.plainNumber(cost.shelfPrice), currency: cost.currency,
                         rateText: Formatters.plainNumber(cost.exchangeRate == 1 && cost.currency == home ? (Decimal(string: defaultRate) ?? 1) : cost.exchangeRate),
                         taxPresetID: match)
    }

    /// The before-tax price in the entry's own currency (what a wishlist stores).
    /// When the typed price already includes tax, the tax is worked out backwards first.
    func shelfPrice(home: String, presets: [TaxPreset]) -> Decimal? {
        guard taxIncluded else { return MoneyParser.parse(priceText.trimmingCharacters(in: .whitespaces), locale: .current) }
        return evaluate(home: home, presets: presets).breakdown?.shelfPrice
    }

    func evaluate(home: String, presets: [TaxPreset], required: Bool = false) -> Result {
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
        let taxes = presets.first { $0.id == taxPresetID }?.components ?? []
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

/// Price, currency, exchange rate and tax fields (for use inside a Form).
struct CostEntryFields: View {
    @Binding var entry: CostEntry
    let home: String
    let presets: [TaxPreset]
    var priceLabel = "Price before tax"

    var body: some View {
        let result = entry.evaluate(home: home, presets: presets)
        let isHome = entry.currency.uppercased() == home.uppercased()
        let label = entry.taxIncluded ? "Total paid (tax included)" : priceLabel
        LabeledContent(label) {
            HStack(spacing: 8) {
                TextField(label, text: $entry.priceText, prompt: Text("0.00"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 90)
                Picker("Currency", selection: $entry.currency) {
                    Text(home).tag(home)
                    if home != "USD" { Text("USD").tag("USD") }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        if let error = result.priceError {
            Text(error).font(.caption).foregroundStyle(.red)
        }
        if !isHome {
            TextField("USD → \(home) rate", text: $entry.rateText, prompt: Text("1.40"))
            if let error = result.rateError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        Picker("Tax", selection: $entry.taxPresetID) {
            Text("No tax").tag(UUID?.none)
            ForEach(presets.filter { !$0.components.isEmpty }) { p in
                Text(p.name).tag(Optional(p.id))
            }
        }
        if entry.taxPresetID != nil {
            Toggle("The price I typed already includes tax", isOn: Binding(get: { entry.taxIncluded }, set: { on in
                // Keep the same purchase: swap the number shown between before-tax and total.
                if let b = entry.evaluate(home: home, presets: presets).breakdown, entry.currency.uppercased() == home.uppercased() {
                    entry.priceText = Formatters.plainNumber(on ? b.total : b.subtotal)
                }
                entry.taxIncluded = on
            }))
            if entry.taxIncluded, let b = entry.evaluate(home: home, presets: presets).breakdown {
                Text("Before tax \(Formatters.money(b.subtotal, currency: home)) + \(Formatters.money(b.taxTotal, currency: home)) tax").font(.caption).foregroundStyle(.secondary)
            }
        }
        if entry.taxPresetID == nil && !UserDefaults.standard.bool(forKey: "hasDefaultTaxHintDismissed")
            && (UserDefaults.standard.string(forKey: SettingsKeys.defaultTaxPresetID) ?? "").isEmpty {
            Text("Tip: pick your province in Settings › General and tax is filled in for you.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// Reads the user's money settings once.
    func moneyDefaults(_ apply: @escaping (_ home: String, _ rate: String, _ presetID: UUID?) -> Void) -> some View {
        modifier(MoneyDefaultsReader(apply: apply))
    }
}

private struct MoneyDefaultsReader: ViewModifier {
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency
    @AppStorage(SettingsKeys.defaultExchangeRate) private var rate = SettingsDefaults.exchangeRate
    @AppStorage(SettingsKeys.defaultTaxPresetID) private var presetID = ""
    @State private var done = false
    let apply: (String, String, UUID?) -> Void

    func body(content: Content) -> some View {
        content.onAppear {
            guard !done else { return }
            done = true
            apply(home, rate, UUID(uuidString: presetID))
        }
    }
}
