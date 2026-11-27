import ArmoryKit
import SwiftData
import SwiftUI

struct PurchasesListView: View {
    @Environment(AppState.self) private var state
    @Query private var firearms: [Firearm]
    @Query private var lots: [AmmoLot]
    @Query private var gear: [GearItem]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var kind: PurchaseKind?
    @State private var year: Int?
    @State private var selection: PurchaseEntry.ID?

    var body: some View {
        let all = PurchaseLedger.entries(firearms: firearms, lots: lots, gear: gear)
        let calendar = Calendar.current
        let years = Array(Set(all.map { calendar.component(.year, from: $0.date) })).sorted(by: >)
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = all.filter { e in
            (kind == nil || e.kind == kind) && (year == nil || calendar.component(.year, from: e.date) == year) &&
            (q.isEmpty || e.title.lowercased().contains(q))
        }
        let totals = PurchaseLedger.totals(shown, kind: nil, year: nil, calendar: calendar)

        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Picker("Kind", selection: $kind) {
                    Text("Everything").tag(PurchaseKind?.none)
                    ForEach(PurchaseKind.allCases) { Text($0.displayName).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Picker("Year", selection: $year) {
                    Text("All years").tag(Int?.none)
                    ForEach(years, id: \.self) { Text(String($0)).tag(Optional($0)) }
                }
                .fixedSize()
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Formatters.money(totals.spent, currency: currency)).font(.title2.weight(.semibold)).monospacedDigit()
                    Text("spent · \(Formatters.money(totals.tax, currency: currency)) tax").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            Divider()
            if all.isEmpty {
                EmptyStateView(title: "No purchases yet", systemImage: "cart", message: "Firearms, ammo and gear you log show up here with what they cost.",
                               actionTitle: "Log a Purchase") { state.sheet = .purchase(.ammo, nil) }
            } else {
                Table(shown, selection: $selection) {
                    TableColumn("Date") { Text($0.date.formatted(date: .abbreviated, time: .omitted)) }.width(min: 90, ideal: 110)
                    TableColumn("Item") { Text($0.title) }
                    TableColumn("Kind") { Text($0.kind.displayName).foregroundStyle(.secondary) }.width(min: 80, ideal: 100)
                    TableColumn("Tax") { Text(Formatters.money($0.tax, currency: currency)).monospacedDigit().foregroundStyle(.secondary) }.width(min: 70, ideal: 90)
                    TableColumn("Total") { Text(Formatters.money($0.total, currency: currency)).monospacedDigit() }.width(min: 80, ideal: 100)
                }
                .contextMenu(forSelectionType: PurchaseEntry.ID.self) { ids in
                    if let id = ids.first, let e = all.first(where: { $0.id == id }) {
                        Button("Open") { open(e) }
                    }
                } primaryAction: { ids in
                    if let id = ids.first, let e = all.first(where: { $0.id == id }) { open(e) }
                }
            }
        }
        .navigationTitle("Purchases")
    }

    private func open(_ e: PurchaseEntry) {
        switch e.kind {
        case .firearm: state.show(firearm: e.id)
        case .ammo: state.show(lot: e.id)
        case .gear: state.sheet = .editPurchase(.gear, e.id)
        }
    }
}
