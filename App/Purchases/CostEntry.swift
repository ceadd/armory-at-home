import ArmoryKit
import SwiftData
import SwiftUI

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
            if let recorded = entry.recordedTaxes {
                Text("As charged — " + recorded.map { "\($0.label) \(Formatters.percent($0.rate))" }.joined(separator: " + "))
                    .tag(Optional(CostEntry.recordedTaxID))
            }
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
        if entry.taxPresetID == nil && !AppStorageSpace.defaults.bool(forKey: "hasDefaultTaxHintDismissed")
            && (AppStorageSpace.defaults.string(forKey: SettingsKeys.defaultTaxPresetID) ?? "").isEmpty {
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
