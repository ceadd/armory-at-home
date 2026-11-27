import ArmoryKit
import SwiftUI

extension StockStatus {
    var label: String {
        switch self {
        case .stocked: "Stocked"
        case .belowTarget: "Below target"
        case .noTarget: "No target"
        }
    }
}

struct CaliberStockTable: View {
    let summaries: [CaliberSummary]
    let currency: String
    var onSelect: (UUID) -> Void

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 0) {
            GridRow {
                Text("Caliber")
                Text("On hand vs. target")
                Text("Rounds").gridColumnAlignment(.trailing)
                Text("Per round").gridColumnAlignment(.trailing)
                Text("Value").gridColumnAlignment(.trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            Divider()
            ForEach(summaries) { s in
                GridRow {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Circle().fill(CaliberPalette.color(s.colorIndex)).frame(width: 8, height: 8)
                            Text(s.name).fontWeight(.semibold)
                        }
                        Text(s.firearmNames.isEmpty ? "No firearms linked" : s.firearmNames.joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(minWidth: 130, alignment: .leading)
                    HStack(spacing: 10) {
                        StockBar(fraction: s.fillFraction, color: s.status == .belowTarget ? .orange : CaliberPalette.color(s.colorIndex))
                        Text(s.status.label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(s.status == .belowTarget ? Color.orange : Color.secondary)
                            .frame(width: 82, alignment: .leading)
                    }
                    .frame(minWidth: 180)
                    Text(Formatters.rounds(s.rounds)).fontWeight(.medium).monospacedDigit()
                    Text(Formatters.perRound(s.averageCostPerRound, currency: currency)).monospacedDigit().foregroundStyle(.secondary)
                    Text(Formatters.moneyShort(s.value, currency: currency)).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .onTapGesture { onSelect(s.id) }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(s.name), \(s.rounds) rounds\(s.target > 0 ? " of \(s.target)" : ""), \(s.status.label)")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onSelect(s.id) }
                Divider().opacity(0.5)
            }
        }
    }
}
