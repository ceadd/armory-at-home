import ArmoryKit
import SwiftUI

struct ActivityList: View {
    let items: [ActivityItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if items.isEmpty {
                Text("Nothing yet.").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).fontWeight(.medium).lineLimit(2)
                        Text(subtitle(item)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if let delta = item.roundsDelta, delta != 0 {
                        Text("\(delta > 0 ? "+" : "−")\(Formatters.rounds(Swift.abs(delta))) rds")
                            .monospacedDigit()
                            .fontWeight(.medium)
                            .foregroundStyle(delta > 0 ? Color.green : Color.primary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func subtitle(_ item: ActivityItem) -> String {
        let date = item.date.formatted(date: .abbreviated, time: .omitted)
        return item.detail.isEmpty ? date : "\(date) · \(item.detail)"
    }
}
