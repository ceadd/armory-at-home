import ArmoryKit
import SwiftData
import SwiftUI

struct LotDetailView: View {
    @Bindable var lot: AmmoLot
    @Environment(AppState.self) private var state
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if lot.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        if let c = lot.caliber { state.selection = .caliber(c.id) }
                    } label: {
                        Text((lot.caliber?.name ?? "No caliber").uppercased() + " · PURCHASE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    Text(lot.product.isEmpty ? "Ammunition" : lot.product).font(.title2.weight(.semibold))
                    Text("Bought \(lot.purchaseDate.formatted(date: .long, time: .omitted))\(lot.store.isEmpty ? "" : " · \(lot.store)")").foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    stat("Left", Formatters.rounds(lot.quantityRemaining), "of \(Formatters.rounds(lot.quantityPurchased))")
                    stat("Per round", Formatters.perRound(lot.costPerRound, currency: currency), "tax included")
                }
                Card(title: "Cost breakdown") {
                    if let c = lot.cost {
                        if c.currency != currency {
                            row("Shelf price", Formatters.money(c.shelfPrice, currency: c.currency))
                            row("Exchange rate", Formatters.plainNumber(c.exchangeRate))
                        }
                        row("Subtotal", Formatters.money(c.subtotal, currency: currency))
                        ForEach(Array(c.taxLines.enumerated()), id: \.offset) { _, t in row("\(t.label) \(Formatters.percent(t.rate))", Formatters.money(t.amount, currency: currency)) }
                        Divider()
                        row("Total paid", Formatters.money(c.total, currency: currency)).fontWeight(.semibold)
                        row("Value left", Formatters.money(lot.remainingValue, currency: currency))
                    } else {
                        Text("No price recorded.").foregroundStyle(.secondary)
                    }
                }
                Card(title: "Details") {
                    row("Type", lot.ammoType.displayName)
                    row("Bullet weight", lot.bulletWeight.isEmpty ? "—" : lot.bulletWeight)
                    row("Box size", lot.roundsPerBox > 0 ? "\(lot.roundsPerBox) rds" : "—")
                    if !lot.notes.isEmpty { Text(lot.notes).foregroundStyle(.secondary) }
                }
                Card(title: "History") {
                    let events = history
                    if events.isEmpty { Text("No rounds used yet.").foregroundStyle(.secondary) }
                    ForEach(events, id: \.id) { e in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(e.title)
                                Text(e.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(e.delta > 0 ? "+" : "−")\(Swift.abs(e.delta))").monospacedDigit()
                        }
                    }
                }
                Card(title: "Receipt") {
                    DocumentList(documents: (lot.attachments ?? []).sorted { $0.addedAt < $1.addedAt }) { $0.lot = lot }
                }
            }
            .padding(18)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Adjust Count…") { state.sheet = .adjustCount(lot.id) }
                Button("Buy Again…") { state.sheet = .purchase(.ammo, buyAgain(lot)) }
                Spacer()
                Button("Edit…") { state.sheet = .editPurchase(.ammo, lot.id) }
            }
            .padding(12)
            .background(.bar)
        }
    }

    private struct Event { let id: UUID; let date: Date; let title: String; let delta: Int }

    private var history: [Event] {
        var e: [Event] = (lot.draws ?? []).map { d in
            Event(id: d.id, date: d.entry?.trip?.date ?? d.createdAt,
                  title: "Range trip" + (d.entry?.firearm.map { " · \($0.displayName)" } ?? ""), delta: -d.rounds)
        }
        e += (lot.adjustments ?? []).map { Event(id: $0.id, date: $0.date, title: $0.reason.isEmpty ? "Adjusted" : $0.reason, delta: $0.delta) }
        return e.sorted { $0.date > $1.date }
    }

    private func stat(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
    }
}
