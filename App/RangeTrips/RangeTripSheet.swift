import ArmoryKit
import SwiftData
import SwiftUI

struct RangeTripSheet: View {
    let tripID: UUID?
    var prefillLines: [(firearmName: String, rounds: Int)] = []
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var trips: [RangeTrip]
    @Query private var firearms: [Firearm]
    @Query private var allCalibers: [Caliber]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    struct Line: Identifiable {
        let id = UUID()
        var firearmID: UUID?
        var caliberID: UUID?
        var roundsText = "50"
        var rounds: Int? { Int(roundsText.trimmingCharacters(in: .whitespaces)) }
    }

    @State private var date = Date.now
    @State private var location = ""
    @State private var notes = ""
    @State private var lines: [Line] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var wishlisted: Set<UUID> = []

    private var existing: RangeTrip? { trips.first { $0.id == tripID } }
    private var ownedFirearms: [Firearm] { firearms.filter { $0.status == .owned }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending } }
    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    private var previousLocations: [String] {
        Array(Set(trips.map(\.location).filter { !$0.isEmpty })).sorted()
    }

    /// Rounds available for a caliber, counting this trip's own rounds as available again when editing.
    private func available(_ c: Caliber) -> Int {
        let mine = (existing?.entries ?? []).filter { $0.caliber?.id == c.id }.reduce(0) { $0 + $1.rounds }
        return c.roundsOnHand + mine
    }

    private func requested(_ c: Caliber) -> Int {
        lines.filter { $0.caliberID == c.id }.reduce(0) { $0 + ($1.rounds ?? 0) }
    }

    private func estimatedCost(_ line: Line) -> Decimal {
        guard let c = allCalibers.first(where: { $0.id == line.caliberID }), let r = line.rounds, r > 0 else { return 0 }
        var needed = r
        var cost: Decimal = 0
        for lot in Inventory.orderedForUse(c.lots ?? []) where needed > 0 {
            let take = min(needed, lot.quantityRemaining)
            cost += Decimal(take) * lot.costPerRound
            needed -= take
        }
        return cost.roundedToCents()
    }

    private var problems: [String] {
        var out: [String] = []
        if lines.isEmpty { out.append("Add at least one firearm or caliber.") }
        for line in lines where line.caliberID == nil { _ = line; out.append("Pick a caliber for each row."); break }
        for line in lines where (line.rounds ?? 0) <= 0 { _ = line; out.append("Rounds must be a whole number above 0."); break }
        for c in calibers where requested(c) > available(c) {
            out.append("Only \(Formatters.rounds(available(c))) rounds of \(c.name) on hand.")
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tripID == nil ? "Log Range Trip" : "Edit Range Trip").font(.title3.weight(.semibold))
                Text("Rounds come out of your oldest purchases first, so costs stay accurate.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Where", text: $location, prompt: Text("Range or location"))
                        .textInputSuggestions {
                            ForEach(previousLocations.filter { location.isEmpty || $0.localizedCaseInsensitiveContains(location) }, id: \.self) {
                                Text($0).textInputCompletion($0)
                            }
                        }
                }
                Section("What did you shoot?") {
                    ForEach($lines) { $line in
                        lineRow($line)
                    }
                    Button("Add Another Firearm") { lines.append(Line()) }
                }
                ForEach(calibers.filter { c in requested(c) > 0 && c.targetRounds > 0 && available(c) - requested(c) < c.targetRounds && requested(c) <= available(c) }) { c in
                    HStack {
                        Label("\(c.name) will drop to \(Formatters.rounds(available(c) - requested(c))) rounds, below your \(Formatters.rounds(c.targetRounds)) target.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(wishlisted.contains(c.id) ? "Added" : "Add to Wishlist") { addToWishlist(c) }
                            .disabled(wishlisted.contains(c.id))
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...4)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack(spacing: 24) {
                VStack(alignment: .leading) {
                    Text("Rounds fired").font(.caption).foregroundStyle(.secondary)
                    Text(Formatters.rounds(lines.reduce(0) { $0 + ($1.rounds ?? 0) })).font(.title2.weight(.semibold)).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text("Ammo cost of this trip").font(.caption).foregroundStyle(.secondary)
                    Text(Formatters.money(lines.reduce(Decimal(0)) { $0 + estimatedCost($1) }, currency: currency)).font(.title2.weight(.semibold)).monospacedDigit()
                }
                Spacer()
                if let first = problems.first {
                    Text(first).font(.callout).foregroundStyle(.red).multilineTextAlignment(.trailing)
                }
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save Trip") { save() }.keyboardShortcut(.defaultAction).disabled(!problems.isEmpty)
            }
            .padding(16)
        }
        .frame(width: 720, height: 640)
        .onAppear(perform: load)
        .alert("Couldn't save trip", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func lineRow(_ line: Binding<Line>) -> some View {
        let l = line.wrappedValue
        let gun = firearms.first { $0.id == l.firearmID }
        let options = gun.map { $0.sortedCalibers } ?? calibers
        let caliber = allCalibers.first { $0.id == l.caliberID }
        let step = caliber.flatMap { c in Inventory.orderedForUse(c.lots ?? []).last?.roundsPerBox }.flatMap { $0 > 0 ? $0 : nil } ?? 50
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Picker("Firearm", selection: line.firearmID) {
                    Text("No firearm").tag(UUID?.none)
                    ForEach(ownedFirearms) { Text($0.displayName).tag(Optional($0.id)) }
                }
                .labelsHidden()
                .frame(minWidth: 180)
                .onChange(of: l.firearmID) { _, new in
                    let cals = firearms.first { $0.id == new }?.sortedCalibers ?? []
                    if cals.count == 1 { line.wrappedValue.caliberID = cals[0].id }
                    else if let id = line.wrappedValue.caliberID, !cals.isEmpty, !cals.contains(where: { $0.id == id }) { line.wrappedValue.caliberID = nil }
                }
                Picker("Caliber", selection: line.caliberID) {
                    Text("Caliber…").tag(UUID?.none)
                    ForEach(options) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden()
                .frame(width: 120)
                Spacer()
                Button {
                    line.wrappedValue.roundsText = "\(max((l.rounds ?? 0) - step, 0))"
                } label: { Image(systemName: "minus") }
                    .accessibilityLabel("Remove \(step) rounds")
                TextField("Rounds", text: line.roundsText)
                    .labelsHidden()
                    .frame(width: 64)
                    .multilineTextAlignment(.center)
                    .font(.title3.monospacedDigit())
                Button {
                    line.wrappedValue.roundsText = "\((l.rounds ?? 0) + step)"
                } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add \(step) rounds")
                Button(role: .destructive) {
                    lines.removeAll { $0.id == l.id }
                } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Remove this row")
            }
            if let c = caliber {
                let left = available(c) - requested(c)
                Text(left >= 0 ? "\(Formatters.rounds(left)) \(c.name) left after · costs \(Formatters.money(estimatedCost(l), currency: currency))"
                               : "\(Formatters.rounds(-left)) more than you have on hand")
                    .font(.caption)
                    .foregroundStyle(requested(c) > available(c) ? Color.red : Color.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let t = existing {
            date = t.date; location = t.location; notes = t.notes
            lines = (t.entries ?? []).sorted { $0.createdAt < $1.createdAt }.map {
                Line(firearmID: $0.firearm?.id, caliberID: $0.caliber?.id, roundsText: "\($0.rounds)")
            }
        } else if !prefillLines.isEmpty {
            lines = prefillLines.compactMap { p in
                guard let g = firearms.first(where: { $0.displayName.hasPrefix(p.firearmName) }) else { return nil }
                return Line(firearmID: g.id, caliberID: g.sortedCalibers.first?.id, roundsText: "\(p.rounds)")
            }
            location = previousLocations.first ?? ""
        } else {
            lines = [Line()]
            location = trips.max { $0.date < $1.date }?.location ?? ""
        }
    }

    private func save() {
        let trip = existing ?? RangeTrip()
        let tripLines: [TripLine] = lines.compactMap { l in
            guard let c = allCalibers.first(where: { $0.id == l.caliberID }), let r = l.rounds else { return nil }
            return TripLine(firearm: firearms.first { $0.id == l.firearmID }, caliber: c, rounds: r)
        }
        do {
            try RangeTripEditor.save(trip, lines: tripLines, in: context)
            trip.date = date
            trip.location = location.trimmingCharacters(in: .whitespaces)
            trip.notes = notes
            try? context.save()
            state.selectedTripID = trip.id
            dismiss()
        } catch let InventoryError.insufficientRounds(caliber, available, _) {
            error = "Only \(Formatters.rounds(available)) rounds of \(caliber) on hand."
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func addToWishlist(_ c: Caliber) {
        let w = WishlistItem()
        w.kind = .ammo
        w.name = "\(c.name) ammo"
        w.currency = currency
        context.insert(w)
        try? context.save()
        wishlisted.insert(c.id)
    }
}
