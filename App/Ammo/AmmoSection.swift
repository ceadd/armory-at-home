import ArmoryKit
import SwiftData
import SwiftUI

struct AmmoSection: View {
    @Environment(AppState.self) private var state
    @Query private var lots: [AmmoLot]

    var body: some View {
        @Bindable var state = state
        ResizableColumns(key: "ammo", side: .trailing, ideal: 340, min: 280, max: 460, otherMin: 400) {
            AmmoListView(selection: $state.selectedLotID)
        } trailing: {
            Group {
                if let id = state.selectedLotID, let lot = lots.first(where: { $0.id == id }) {
                    LotDetailView(lot: lot).id(lot.id)
                } else if lots.isEmpty {
                    EmptyStateView(title: "No ammunition yet", systemImage: "shippingbox",
                                   message: "Log a purchase and the app works out cost per round and keeps stock up to date.",
                                   actionTitle: "Log a Purchase") { state.sheet = .purchase(.ammo, nil) }
                } else {
                    EmptyStateView(title: "Select a purchase", systemImage: "shippingbox", message: "Pick a box of ammo to see its details.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Ammunition")
    }
}

struct AmmoListView: View {
    @Binding var selection: UUID?
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var allCalibers: [Caliber]
    @Query private var lots: [AmmoLot]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @AppStorage("ammo.showEmpty") private var showEmpty = false
    @State private var pendingDelete: AmmoLot?

    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }

    private func visibleLots(_ c: Caliber) -> [AmmoLot] {
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return Inventory.orderedForUse(c.lots ?? [])
            .filter { showEmpty || $0.quantityRemaining > 0 }
            .filter { q.isEmpty || $0.product.lowercased().contains(q) || $0.store.lowercased().contains(q) || c.name.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("Show empty boxes", isOn: $showEmpty).toggleStyle(.checkbox)
                Spacer()
                Button {
                    state.sheet = .purchase(.ammo, nil)
                } label: {
                    Label("Log Purchase", systemImage: "plus")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()
            List(selection: $selection) {
                ForEach(calibers) { c in
                    let rows = visibleLots(c)
                    if !rows.isEmpty || (state.searchText.isEmpty && (c.lots ?? []).isEmpty) {
                        Section {
                            ForEach(rows) { lot in
                                row(lot).tag(lot.id)
                                    .contextMenu {
                                        Button("Edit…") { state.sheet = .editPurchase(.ammo, lot.id) }
                                        Button("Adjust Count…") { state.sheet = .adjustCount(lot.id) }
                                        Button("Buy Again…") { state.sheet = .purchase(.ammo, buyAgain(lot)) }
                                        Divider()
                                        Button("Delete…", role: .destructive) { pendingDelete = lot }
                                    }
                            }
                            if rows.isEmpty {
                                Text("No ammo logged yet").font(.callout).foregroundStyle(.secondary)
                            }
                        } header: {
                            header(c)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .onDeleteCommand {
                if let id = selection, let lot = lots.first(where: { $0.id == id }) { pendingDelete = lot }
            }
        }
        .confirmationDialog("Delete this purchase?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { lot in
            Button("Delete", role: .destructive) {
                if selection == lot.id { selection = nil }
                ArmoryLog.library.notice("Deleting purchase \(lot.id, privacy: .public)")
                context.delete(lot)
                context.saveOrAlert()
                pendingDelete = nil
            }
        } message: { lot in
            Text((lot.draws ?? []).isEmpty ? "\(Formatters.rounds(lot.quantityRemaining)) rounds will be removed from stock." :
                    "\(Formatters.rounds(lot.quantityRemaining)) rounds will be removed from stock. Past range trips keep their round counts and costs.")
        }
    }

    private func header(_ c: Caliber) -> some View {
        let rounds = c.roundsOnHand
        let value = (c.lots ?? []).reduce(Decimal(0)) { $0 + $1.remainingValue }
        return HStack(spacing: 8) {
            Circle().fill(CaliberPalette.color(c.colorIndex)).frame(width: 8, height: 8)
            Text(c.name).font(.headline).foregroundStyle(.primary)
            if c.targetRounds > 0 && rounds < c.targetRounds {
                Text("Below target").font(.caption.weight(.medium)).foregroundStyle(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
            }
            Spacer()
            Text("\(Formatters.rounds(rounds)) rds · \(Formatters.money(value, currency: currency))\(rounds > 0 ? " · avg \(Formatters.perRound(value / Decimal(rounds), currency: currency))" : "")")
                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
    }

    private func row(_ lot: AmmoLot) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lot.product.isEmpty ? "\(lot.caliber?.name ?? "") ammo" : lot.product).fontWeight(.medium).lineLimit(2)
                Text("\(lot.purchaseDate.formatted(date: .abbreviated, time: .omitted))\(lot.store.isEmpty ? "" : " · \(lot.store)")")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Formatters.rounds(lot.quantityRemaining)) left").monospacedDigit().fontWeight(.medium)
                    .foregroundStyle(lot.quantityRemaining == 0 ? .secondary : .primary)
                Text("of \(Formatters.rounds(lot.quantityPurchased))").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 72, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.perRound(lot.costPerRound, currency: currency)).monospacedDigit()
                Text("per rd").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 64, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatters.money(lot.remainingValue, currency: currency)).monospacedDigit()
                Text("value left").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 74, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

func buyAgain(_ lot: AmmoLot) -> PurchasePrefill {
    var p = PurchasePrefill(caliberID: lot.caliber?.id, product: lot.product)
    p.bulletWeight = lot.bulletWeight
    p.ammoType = lot.ammoType
    if let cost = lot.cost {
        p.shelfPrice = cost.shelfPrice
        p.currency = cost.currency
        p.taxComponents = cost.taxLines.map { TaxComponent(label: $0.label, rate: $0.rate) }
    }
    if lot.roundsPerBox > 0 {
        p.roundsPerBox = lot.roundsPerBox
        p.boxes = max(lot.quantityPurchased / lot.roundsPerBox, 1)
    } else {
        p.boxes = 1
        p.roundsPerBox = lot.quantityPurchased
    }
    return p
}
