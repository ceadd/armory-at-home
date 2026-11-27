import ArmoryKit
import SwiftUI

struct AttentionList: View {
    let items: [AttentionItem]
    var onSelect: (AttentionItem) -> Void
    private let limit = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty {
                Label("All good — nothing needs attention.", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            ForEach(items.prefix(limit)) { item in
                Button { onSelect(item) } label: { row(item) }
                    .buttonStyle(.plain)
            }
            if items.count > limit {
                Text("and \(items.count - limit) more").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ item: AttentionItem) -> some View {
        let (icon, tint, title, detail) = describe(item)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func describe(_ item: AttentionItem) -> (String, Color, String, String) {
        switch item {
        case let .belowTarget(_, name, rounds, target):
            ("exclamationmark.triangle.fill", .orange, "\(name) is below target", "\(Formatters.rounds(rounds)) of \(Formatters.rounds(target)) rounds")
        case let .missingEstimate(_, name):
            ("questionmark.circle.fill", .blue, "No value estimate for \(name)", "Counted at what you paid for now")
        case let .staleValue(_, name, updated):
            ("clock.fill", .blue, "\(name)'s value is over a year old", "Last updated \(updated.formatted(date: .abbreviated, time: .omitted))")
        case let .missingReceipt(_, name):
            ("doc.fill", .blue, "No receipt for \(name)", "Attach one to keep your records complete")
        }
    }
}
