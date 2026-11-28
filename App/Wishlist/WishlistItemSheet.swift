import ArmoryKit
import SwiftData
import SwiftUI

struct WishlistItemSheet: View {
    let itemID: UUID?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [WishlistItem]
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency
    @State private var name = ""
    @State private var kind: WishlistKind = .ammo
    @State private var cost = CostEntry()
    @State private var quantityText = "1"
    @State private var url = ""
    @State private var notes = ""
    @State private var loaded = false

    private var existing: WishlistItem? { items.first { $0.id == itemID } }
    private var quantity: Int? { Int(quantityText.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil } }
    private var result: CostEntry.Result { cost.evaluate(home: home, presets: presets, required: true) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(itemID == nil ? "Add to Wishlist" : "Edit Wishlist Item").font(.title3.weight(.semibold)).padding([.horizontal, .top], 20)
            Form {
                TextField("Item", text: $name, prompt: Text("e.g. 9mm 115 gr FMJ, 500 rds"))
                Picker("Kind", selection: $kind) { ForEach(WishlistKind.allCases) { Text($0.displayName).tag($0) } }
                CostEntryFields(entry: $cost, home: home, presets: presets, priceLabel: "Price each")
                TextField("Quantity", text: $quantityText)
                if quantity == nil { Text("Enter a whole number above 0.").font(.caption).foregroundStyle(.red) }
                if let b = result.breakdown, let q = quantity {
                    LabeledContent("Total after tax") { Text(Formatters.money(b.total * Decimal(q), currency: home)).fontWeight(.semibold) }
                }
                TextField("Link", text: $url, prompt: Text("Optional web page"))
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...4)
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(itemID == nil ? "Add" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || quantity == nil || result.breakdown == nil)
            }
            .padding(20)
        }
        .frame(width: 480)
        .moneyDefaults { home, rate, presetID in
            guard !loaded else { return }
            loaded = true
            cost = CostEntry.from(nil, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
            if let w = existing {
                name = w.name; kind = w.kind; quantityText = "\(w.quantity)"; url = w.url; notes = w.notes
                cost.priceText = Formatters.plainNumber(w.price); cost.currency = w.currency
                cost.rateText = Formatters.plainNumber(w.exchangeRate); cost.taxPresetID = w.taxPresetID
            }
        }
    }

    private func save() {
        guard let q = quantity, let price = MoneyParser.parse(cost.priceText, locale: .current) else { return }
        let w = existing ?? WishlistItem()
        w.name = name.trimmingCharacters(in: .whitespaces)
        w.kind = kind
        w.price = price
        w.currency = cost.currency
        w.exchangeRate = cost.currency == home ? 1 : (MoneyParser.parse(cost.rateText, locale: .current) ?? 1)
        w.taxPresetID = cost.taxPresetID
        w.quantity = q
        w.url = url
        w.notes = notes
        if existing == nil { context.insert(w) }
        context.saveOrAlert()
        dismiss()
    }
}
