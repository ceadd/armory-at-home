import ArmoryKit
import SwiftData
import SwiftUI

/// Why the count of a box is being corrected.
enum CountReason: String, CaseIterable, Identifiable {
    case usedOffTrip, recounted
    var id: String { rawValue }
    var label: String { self == .usedOffTrip ? "Used some (not at a logged range trip)" : "Miscounted what was left" }
    var stored: String { self == .usedOffTrip ? AmmoLot.usedOffTripReason : AmmoLot.recountedReason }
}

/// Correct how many rounds are left in a box. Cost per round never changes.
struct AdjustCountSheet: View {
    let lotID: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var lots: [AmmoLot]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var newCountText = ""
    @State private var reason: CountReason = .usedOffTrip
    @State private var note = ""
    @State private var error: String?

    private var lot: AmmoLot? { lots.first { $0.id == lotID } }
    private var newCount: Int? { CountParser.parse(newCountText) }
    private var valid: Bool {
        guard let lot, let n = newCount else { return false }
        return n >= 0 && n <= lot.maxRemaining && n != lot.quantityRemaining
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Correct Rounds Left").font(.title3.weight(.semibold)).padding([.horizontal, .top], 20)
            if let lot {
                Form {
                    LabeledContent("Now", value: "\(Formatters.rounds(lot.quantityRemaining)) of \(Formatters.rounds(lot.quantityPurchased)) left")
                    TextField("Rounds left", text: $newCountText)
                    countMessage(lot)
                    Picker("Why", selection: $reason) {
                        ForEach(CountReason.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.radioGroup)
                    TextField("Note", text: $note, prompt: Text("Optional"))
                    Text("Cost per round stays \(Formatters.perRound(lot.costPerRound, currency: currency)). It's always what you paid ÷ the \(Formatters.rounds(lot.quantityPurchased)) rounds you bought.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .formStyle(.grouped)
                .onAppear { newCountText = "\(lot.quantityRemaining)" }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
            .padding(20)
        }
        .frame(width: 460)
        .alert("Couldn't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    @ViewBuilder private func countMessage(_ lot: AmmoLot) -> some View {
        if let n = newCount {
            if n < 0 || n > lot.maxRemaining {
                Text(maxText(lot)).font(.caption).foregroundStyle(.red)
            } else if n != lot.quantityRemaining {
                Text("\(n > lot.quantityRemaining ? "+" : "−")\(Swift.abs(n - lot.quantityRemaining)) rounds").font(.caption).foregroundStyle(.secondary)
            }
        } else if !newCountText.isEmpty {
            Text("Enter a whole number.").font(.caption).foregroundStyle(.red)
        }
    }

    private func maxText(_ lot: AmmoLot) -> String {
        lot.roundsOnTrips > 0
            ? "Enter 0 to \(Formatters.rounds(lot.maxRemaining)): you bought \(Formatters.rounds(lot.quantityPurchased)) and range trips used \(Formatters.rounds(lot.roundsOnTrips)). If you bought more, edit the purchase quantity."
            : "Enter 0 to \(Formatters.rounds(lot.maxRemaining)). If you bought more than \(Formatters.rounds(lot.quantityPurchased)), edit the purchase quantity."
    }

    private func save() {
        guard let lot, let n = newCount else { return }
        let text = note.trimmingCharacters(in: .whitespaces)
        do {
            try lot.adjustRemaining(to: n, reason: text.isEmpty ? reason.stored : "\(reason.stored): \(text)", in: context)
            ArmoryLog.library.notice("Correcting rounds left on purchase \(lotID, privacy: .public)")
            try context.save()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
