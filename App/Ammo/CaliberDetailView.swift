import ArmoryKit
import SwiftData
import SwiftUI

struct CaliberDetailView: View {
    let caliberID: UUID
    @Environment(AppState.self) private var state
    @Query private var calibers: [Caliber]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    var body: some View {
        if let c = calibers.first(where: { $0.id == caliberID }) {
            content(c)
        } else {
            EmptyStateView(title: "Caliber not found", systemImage: "questionmark.circle", message: "It may have been deleted.")
        }
    }

    private func content(_ c: Caliber) -> some View {
        let lots = Inventory.orderedForUse(c.lots ?? [])
        let rounds = c.roundsOnHand
        let value = lots.reduce(Decimal(0)) { $0 + $1.remainingValue }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Circle().fill(CaliberPalette.color(c.colorIndex)).frame(width: 14, height: 14)
                    Text(c.name).font(.largeTitle.weight(.semibold))
                    Spacer()
                    Button("Edit Caliber…") { state.sheet = .caliberEditor(c.id) }
                    Button("Log Purchase…") { state.sheet = .purchase(.ammo, PurchasePrefill(caliberID: c.id)) }
                        .buttonStyle(.borderedProminent)
                }
                HStack(spacing: 14) {
                    StatCard(title: "On hand", value: Formatters.rounds(rounds)) {
                        Text(c.targetRounds > 0 ? "Target \(Formatters.rounds(c.targetRounds))" : "No target set")
                    }
                    StatCard(title: "Value", value: Formatters.money(value, currency: currency)) {
                        Text(rounds > 0 ? "Avg \(Formatters.perRound(value / Decimal(rounds), currency: currency)) per round" : "—")
                    }
                    StatCard(title: "Firearms", value: "\((c.firearms ?? []).count)") {
                        Text("use this caliber")
                    }
                }
                if c.targetRounds > 0 {
                    StockBar(fraction: min(Double(rounds) / Double(c.targetRounds), 1), color: rounds < c.targetRounds ? .orange : CaliberPalette.color(c.colorIndex), height: 10)
                        .accessibilityLabel("\(rounds) of \(c.targetRounds) rounds")
                }
                Card(title: "Purchases (used oldest first)") {
                    if lots.isEmpty { Text("No ammo logged for \(c.name) yet.").foregroundStyle(.secondary) }
                    ForEach(lots) { lot in
                        Button { state.show(lot: lot.id) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(lot.product.isEmpty ? "Ammunition" : lot.product)
                                    Text(lot.purchaseDate.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(Formatters.rounds(lot.quantityRemaining)) / \(Formatters.rounds(lot.quantityPurchased))").monospacedDigit()
                                Text(Formatters.perRound(lot.costPerRound, currency: currency)).monospacedDigit().foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                Card(title: "Firearms") {
                    let guns = (c.firearms ?? []).sorted { $0.displayName < $1.displayName }
                    if guns.isEmpty { Text("No firearms use \(c.name) yet.").foregroundStyle(.secondary) }
                    ForEach(guns) { g in
                        Button(g.displayName) { state.show(firearm: g.id) }.buttonStyle(.link)
                    }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(c.name)
    }
}
