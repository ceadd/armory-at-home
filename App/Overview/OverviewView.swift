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
    @Query private var gear: [GearItem]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @AppStorage(SettingsKeys.autoBackupEnabled) private var autoBackupOn = false
    @AppStorage(AutoBackupController.lastErrorKey) private var backupError = ""
    /// Width available to the page, so it can rearrange instead of spilling off the window.
    @State private var pageWidth: CGFloat = 1000

    var body: some View {
        if firearms.isEmpty && lots.isEmpty && gear.isEmpty {
            WelcomeView()
        } else {
            let stats = OverviewStats.compute(firearms: firearms, calibers: calibers, gear: gear, now: .now)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if autoBackupOn && !backupError.isEmpty && !LaunchOptions.current.demo { backupWarning }
                    statRow(stats)
                    if pageWidth >= 960 {
                        HStack(alignment: .top, spacing: 16) {
                            stockCard(stats).layoutPriority(1)
                            VStack(spacing: 16) {
                                attentionCard(stats)
                                activityCard
                            }
                            .frame(minWidth: 280, idealWidth: 340, maxWidth: 380)
                        }
                    } else {
                        stockCard(stats)
                        HStack(alignment: .top, spacing: 16) {
                            attentionCard(stats)
                            activityCard
                        }
                    }
                }
                .padding(24)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle("Overview")
        }
    }

    private var backupWarning: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Automatic backups need attention").fontWeight(.semibold)
                Text(backupError).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            SettingsLink { Text("Open Settings…") }
        }
        .padding(14)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    private func stockCard(_ stats: OverviewStats) -> some View {
        Card(title: "Ammunition by caliber") {
            if stats.calibers.isEmpty {
                Text("Add a caliber to start tracking stock.").foregroundStyle(.secondary)
            } else {
                CaliberStockTable(summaries: stats.calibers, currency: currency) { state.selection = .caliber($0) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func attentionCard(_ stats: OverviewStats) -> some View {
        Card(title: "Needs attention") {
            AttentionList(items: stats.attention, onSelect: open)
        }
    }

    private var activityCard: some View {
        Card(title: "Recent activity") {
            ActivityList(items: ActivityFeed.recent(firearms: firearms, lots: lots, trips: trips, adjustments: adjustments, gear: gear, limit: 6))
        }
    }

    private func statRow(_ s: OverviewStats) -> some View {
        let diff = s.collectionValue - s.paidTotal
        let restricted = s.classificationCounts[.restricted, default: 0] + s.classificationCounts[.prohibited, default: 0]
        let columns = pageWidth >= 960 ? 5 : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columns), spacing: 14) {
            StatCard(title: "Total value", value: Formatters.moneyShort(s.totalValue, currency: currency)) {
                Text("Guns, ammo and gear")
            }
            StatCard(title: "Gun collection value", value: Formatters.moneyShort(s.collectionValue, currency: currency)) {
                HStack(spacing: 4) {
                    Text("\(s.firearmCount) firearm\(s.firearmCount == 1 ? "" : "s")\(restricted > 0 ? " (\(restricted) restricted)" : "") ·")
                    Text(Formatters.signedMoney(diff, currency: currency, short: true))
                        .foregroundStyle(diff < 0 ? Color.red : Color.green)
                }
                .help("Paid \(Formatters.moneyShort(s.paidTotal, currency: currency))")
            }
            StatCard(title: "Gear value", value: Formatters.moneyShort(s.gearValue, currency: currency)) {
                Text("\(s.gearCount) item\(s.gearCount == 1 ? "" : "s") · paid \(Formatters.moneyShort(s.gearPaid, currency: currency))")
            }
            StatCard(title: "Ammo value", value: Formatters.moneyShort(s.ammoValue, currency: currency)) {
                Text("Avg \(Formatters.perRound(s.averageCostPerRound, currency: currency)) per round")
            }
            StatCard(title: "Rounds on hand", value: Formatters.rounds(s.roundsOnHand)) {
                Text("Across \(s.calibers.filter { $0.rounds > 0 }.count) calibers")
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
