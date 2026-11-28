import ArmoryKit
import SwiftUI

/// Live maths beside the purchase form.
struct PurchaseSummaryPanel: View {
    let breakdown: CostBreakdown?
    let currency: String
    var perRound: Decimal?
    var caliberName: String?
    var caliberAverage: Decimal?
    var stockAfter: (rounds: Int, added: Int, target: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Calculated for you").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            if let b = breakdown {
                if b.currency != currency {
                    line("\(Formatters.money(b.shelfPrice, currency: b.currency)) × \(Formatters.plainNumber(b.exchangeRate))", Formatters.money(b.subtotal, currency: currency))
                } else {
                    line("Subtotal", Formatters.money(b.subtotal, currency: currency))
                }
                ForEach(Array(b.taxLines.enumerated()), id: \.offset) { _, t in
                    line("\(t.label) \(Formatters.percent(t.rate))", Formatters.money(t.amount, currency: currency))
                }
                Divider()
                HStack {
                    Text("Total").fontWeight(.semibold)
                    Spacer()
                    Text(Formatters.money(b.total, currency: currency)).fontWeight(.semibold).monospacedDigit()
                }
                .font(.title3)
            } else {
                Text("Enter a price to see the total.").foregroundStyle(.secondary)
            }

            if let perRound {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cost per round").foregroundStyle(.secondary)
                    Text(Formatters.perRound(perRound, currency: currency)).font(.system(size: 26, weight: .semibold)).monospacedDigit()
                    if let avg = caliberAverage, avg > 0, let name = caliberName {
                        let change = ((perRound - avg) / avg * 100)
                        let pct = NSDecimalNumber(decimal: change).doubleValue
                        if abs(pct) < 1 {
                            Text("About the same as your \(name) average").font(.callout).foregroundStyle(.secondary)
                        } else {
                            Text("\(Int(abs(pct).rounded()))% \(pct > 0 ? "more" : "less") than your \(name) average (\(Formatters.perRound(avg, currency: currency)))")
                                .font(.callout)
                                .foregroundStyle(pct > 0 ? Color.orange : Color.green)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }

            if let s = stockAfter, let name = caliberName {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(name) after this purchase").foregroundStyle(.secondary)
                    if s.target > 0 {
                        StockBar(fraction: min(Double(s.rounds) / Double(s.target), 1), color: s.rounds < s.target ? .orange : .accentColor)
                        Text("\(Formatters.rounds(s.rounds)) of \(Formatters.rounds(s.target)) target (+\(Formatters.rounds(s.added)))")
                    } else {
                        Text("\(Formatters.rounds(s.rounds)) rounds (+\(Formatters.rounds(s.added)))")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.background.secondary)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
    }
}
