import ArmoryKit
import SwiftData
import SwiftUI

/// Correct the count of a box by hand (found a few, dropped some, gave some away).
struct AdjustCountSheet: View {
    let lotID: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var lots: [AmmoLot]
    @State private var newCountText = ""
    @State private var reason = ""

    private var lot: AmmoLot? { lots.first { $0.id == lotID } }
    private var newCount: Int? { Int(newCountText.trimmingCharacters(in: .whitespaces)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Adjust Count").font(.title3.weight(.semibold)).padding([.horizontal, .top], 20)
            if let lot {
                Form {
                    LabeledContent("Currently", value: "\(Formatters.rounds(lot.quantityRemaining)) rounds")
                    TextField("Actual count", text: $newCountText)
                    if let n = newCount {
                        if n < 0 {
                            Text("The count can't be below 0.").font(.caption).foregroundStyle(.red)
                        } else if n != lot.quantityRemaining {
                            Text("\(n > lot.quantityRemaining ? "+" : "−")\(Swift.abs(n - lot.quantityRemaining)) rounds").foregroundStyle(.secondary)
                        }
                    } else if !newCountText.isEmpty {
                        Text("Enter a whole number.").font(.caption).foregroundStyle(.red)
                    }
                    TextField("Reason", text: $reason, prompt: Text("e.g. Recounted, gave some away"))
                }
                .formStyle(.grouped)
                .onAppear { newCountText = "\(lot.quantityRemaining)" }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newCount == nil || (newCount ?? -1) < 0 || newCount == lot?.quantityRemaining)
            }
            .padding(20)
        }
        .frame(width: 400)
    }

    private func save() {
        guard let lot, let n = newCount, n >= 0 else { return }
        let adj = StockAdjustment()
        adj.delta = n - lot.quantityRemaining
        adj.reason = reason.trimmingCharacters(in: .whitespaces).isEmpty ? "Recounted" : reason
        adj.date = .now
        context.insert(adj)
        adj.lot = lot
        lot.quantityRemaining = n
        if n > lot.quantityPurchased { lot.quantityPurchased = n }
        try? context.save()
        dismiss()
    }
}
