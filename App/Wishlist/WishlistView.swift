import ArmoryKit
import SwiftData
import SwiftUI

struct WishlistView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \WishlistItem.createdAt) private var items: [WishlistItem]
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency
    @State private var selection: WishlistItem.ID?
    @State private var pendingDelete: WishlistItem?

    private func total(_ w: WishlistItem) -> Decimal? {
        let taxes = presets.first { $0.id == w.taxPresetID }?.components ?? []
        guard let b = try? TaxCalculator.breakdown(shelfPrice: w.price, currency: w.currency, homeCurrency: home,
                                                    exchangeRate: w.exchangeRate, taxes: taxes) else { return nil }
        return b.total * Decimal(max(w.quantity, 1))
    }

    var body: some View {
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = items.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.notes.lowercased().contains(q) }
        let grand = shown.reduce(Decimal(0)) { $0 + (total($1) ?? 0) }
        VStack(spacing: 0) {
            HStack {
                Button { state.sheet = .wishlistItem(nil) } label: { Label("Add Item", systemImage: "plus") }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Formatters.money(grand, currency: home)).font(.title2.weight(.semibold)).monospacedDigit()
                    Text("after tax for \(shown.count) item\(shown.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            Divider()
            if items.isEmpty {
                EmptyStateView(title: "Your wishlist is empty", systemImage: "heart",
                               message: "Plan what to buy next and see the after-tax total before you spend.",
                               actionTitle: "Add Item") { state.sheet = .wishlistItem(nil) }
            } else {
                Table(shown, selection: $selection) {
                    TableColumn("Item") { w in
                        VStack(alignment: .leading) {
                            Text(w.name)
                            if !w.notes.isEmpty { Text(w.notes).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        .help(w.name)
                    }
                    .width(min: 170, ideal: 260)
                    TableColumn("Kind") { Text($0.kind.displayName).foregroundStyle(.secondary) }.width(min: 56, ideal: 90)
                    TableColumn("Qty") { Text("\($0.quantity)").monospacedDigit() }.width(40)
                    TableColumn("Price") { Text(Formatters.money($0.price, currency: $0.currency)).monospacedDigit() }.width(min: 64, ideal: 90)
                    TableColumn("After tax") { w in
                        Text(total(w).map { Formatters.money($0, currency: home) } ?? "—").monospacedDigit().fontWeight(.medium)
                    }
                    .width(min: 70, ideal: 100)
                    TableColumn("") { w in
                        HStack(spacing: 10) {
                            Button("Mark as Bought") { markBought(w) }.controlSize(.small)
                            Button { state.sheet = .wishlistItem(w.id) } label: { Image(systemName: "pencil") }
                                .buttonStyle(.borderless).help("Edit").accessibilityLabel("Edit \(w.name)")
                            Button { pendingDelete = w } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).help("Delete").accessibilityLabel("Delete \(w.name)")
                        }
                    }
                    .width(190)
                }
                .contextMenu(forSelectionType: WishlistItem.ID.self) { ids in
                    if let id = ids.first, let w = items.first(where: { $0.id == id }) {
                        Button("Mark as Bought…") { markBought(w) }
                        Button("Edit…") { state.sheet = .wishlistItem(w.id) }
                        if let url = WebLink.url(from: w.url) { Link("Open Link", destination: url) }
                        Divider()
                        Button("Delete…", role: .destructive) { pendingDelete = w }
                    }
                } primaryAction: { ids in
                    if let id = ids.first { state.sheet = .wishlistItem(id) }
                }
                .onDeleteCommand {
                    if let id = selection, let w = items.first(where: { $0.id == id }) { pendingDelete = w }
                }
            }
        }
        .navigationTitle("Wishlist")
        .confirmationDialog("Delete \(pendingDelete?.name ?? "this item")?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            presenting: pendingDelete) { w in
            Button("Delete", role: .destructive) { pendingDelete = nil; ArmoryLog.library.notice("Deleting wishlist item \(w.id, privacy: .public)"); context.delete(w); context.saveOrAlert() }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
    }

    private func markBought(_ w: WishlistItem) {
        switch w.kind {
        case .firearm:
            state.sheet = .firearmFromWishlist(w.id)
        case .ammo, .gear:
            // The wishlist stores a price for each; a purchase records what the whole order cost.
            var p = PurchasePrefill(product: w.name, shelfPrice: WishlistMath.orderPrice(each: w.price, quantity: w.quantity),
                                    currency: w.currency, taxPresetID: w.taxPresetID)
            p.exchangeRate = w.exchangeRate
            p.wishlistItemID = w.id
            if w.kind == .ammo { p.boxes = max(w.quantity, 1) }
            state.sheet = .purchase(w.kind == .ammo ? .ammo : .gear, p)
        }
    }
}
