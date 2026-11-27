import ArmoryKit
import SwiftData
import SwiftUI

struct OverviewView: View {
    @Environment(AppState.self) private var state
    @Query private var firearms: [Firearm]
    @Query private var calibers: [Caliber]
    @Query private var lots: [AmmoLot]
    @Query private var trips: [RangeTrip]
    @Query private var adjustments: [StockAdjustment]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    var body: some View {
        if firearms.isEmpty && lots.isEmpty {
            WelcomeView()
        } else {
            let stats = OverviewStats.compute(firearms: firearms, calibers: calibers, now: .now)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statRow(stats)
                    HStack(alignment: .top, spacing: 16) {
                        Card(title: "Ammunition by caliber") {
                            if stats.calibers.isEmpty {
                                Text("Add a caliber to start tracking stock.").foregroundStyle(.secondary)
                            } else {
                                CaliberStockTable(summaries: stats.calibers, currency: currency) { state.selection = .caliber($0) }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .layoutPriority(1)
                        VStack(spacing: 16) {
                            Card(title: "Needs attention") {
                                AttentionList(items: stats.attention, onSelect: open)
                            }
                            Card(title: "Recent activity") {
                                ActivityList(items: ActivityFeed.recent(firearms: firearms, lots: lots, trips: trips, adjustments: adjustments, limit: 6))
                            }
                        }
                        .frame(minWidth: 280, idealWidth: 340, maxWidth: 380)
                    }
                }
                .padding(24)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle("Overview")
        }
    }

    private func statRow(_ s: OverviewStats) -> some View {
        let diff = s.collectionValue - s.paidTotal
        let restricted = s.classificationCounts[.restricted, default: 0] + s.classificationCounts[.prohibited, default: 0]
        return HStack(spacing: 14) {
            StatCard(title: "Collection value", value: Formatters.moneyShort(s.collectionValue, currency: currency)) {
                HStack(spacing: 4) {
                    Text("Paid \(Formatters.moneyShort(s.paidTotal, currency: currency)) ·")
                    Text(Formatters.signedMoney(diff, currency: currency, short: true))
                        .foregroundStyle(diff < 0 ? Color.red : Color.green)
                }
            }
            StatCard(title: "Firearms", value: "\(s.firearmCount)") {
                Text(restricted > 0 ? "\(s.firearmCount - restricted) non-restricted · \(restricted) restricted" : "All non-restricted")
            }
            StatCard(title: "Rounds on hand", value: Formatters.rounds(s.roundsOnHand)) {
                Text("Across \(s.calibers.filter { $0.rounds > 0 }.count) calibers")
            }
            StatCard(title: "Ammo value", value: Formatters.moneyShort(s.ammoValue, currency: currency)) {
                Text("Avg \(Formatters.perRound(s.averageCostPerRound, currency: currency)) per round")
            }
        }
    }

    private func open(_ item: AttentionItem) {
        switch item {
        case let .belowTarget(id, _, _, _): state.selection = .caliber(id)
        case let .missingEstimate(id, _), let .staleValue(id, _, _), let .missingReceipt(id, _): state.show(firearm: id)
        }
    }
}
