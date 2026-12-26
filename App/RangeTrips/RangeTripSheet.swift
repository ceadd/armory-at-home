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
    @Query private var allLots: [AmmoLot]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    struct Line: Identifiable {
        let id = UUID()
        var firearmID: UUID?
        var caliberID: UUID?
        var lotID: UUID?
        var roundsText = "50"
        /// The saved row this came from, when its ammo can't be picked again (its purchase was deleted, or it used several).
        var recordedID: UUID?
        var rounds: Int? { CountParser.parse(roundsText) }
    }

    @State private var date = Date.now
    @State private var location = ""
    @State private var notes = ""
    @State private var lines: [Line] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var wishlisted: Set<UUID> = []

    private var existing: RangeTrip? { trips.first { $0.id == tripID } }
    /// Owned firearms, plus any sold one this trip already lists (so editing an old trip still shows it).
    private var ownedFirearms: [Firearm] { firearms.filter { g in g.status == .owned || lines.contains { $0.firearmID == g.id } }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending } }
    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    private var previousLocations: [String] { Array(Set(trips.map(\.location).filter { !$0.isEmpty })).sorted() }

    // MARK: Stock maths (this trip's own rounds count as available again when editing)

    /// The saved row a line keeps as recorded: nothing about its ammo, caliber or rounds was changed.
    private func kept(_ line: Line) -> RangeTripEntry? {
        guard line.lotID == nil, let e = recorded(line), line.rounds == e.rounds, line.caliberID == e.caliber?.id else { return nil }
        return e
    }
    private func recorded(_ line: Line) -> RangeTripEntry? {
        guard let id = line.recordedID else { return nil }
        return (existing?.entries ?? []).first { $0.id == id }
    }
    /// Rounds that go back into stock when this trip is saved again (kept rows stay used).
    private var releasedDraws: [LotDraw] {
        let keptIDs = Set(lines.compactMap { kept($0)?.id })
        return (existing?.entries ?? []).filter { !keptIDs.contains($0.id) }.flatMap { $0.draws ?? [] }
    }
    private func ownRounds(in lot: AmmoLot) -> Int {
        releasedDraws.filter { $0.lot?.id == lot.id }.reduce(0) { $0 + $1.rounds }
    }
    private func available(_ lot: AmmoLot) -> Int { lot.quantityRemaining + ownRounds(in: lot) }
    private func available(_ c: Caliber) -> Int {
        let mine = releasedDraws.filter { $0.lot?.caliber?.id == c.id }.reduce(0) { $0 + $1.rounds }
        return c.roundsOnHand + mine
    }
    private func requested(_ lot: AmmoLot) -> Int { lines.filter { $0.lotID == lot.id }.reduce(0) { $0 + ($1.rounds ?? 0) } }
    private func requested(_ c: Caliber) -> Int { lines.filter { $0.caliberID == c.id && kept($0) == nil }.reduce(0) { $0 + ($1.rounds ?? 0) } }

    /// Boxes of a caliber that can be picked: anything with rounds left, plus boxes this trip already used.
    private func choices(for caliberID: UUID?) -> [AmmoLot] {
        guard let c = allCalibers.first(where: { $0.id == caliberID }) else { return [] }
        return Inventory.orderedForUse(c.lots ?? []).filter { available($0) > 0 }
    }

    private func lotLabel(_ lot: AmmoLot) -> String {
        let name = lot.product.isEmpty ? "Bought \(lot.purchaseDate.formatted(date: .abbreviated, time: .omitted))" : lot.product
        return "\(name) · \(Formatters.rounds(available(lot))) left · \(Formatters.perRound(lot.costPerRound, currency: currency))/rd"
    }

    private func cost(_ line: Line) -> Decimal {
        if let e = kept(line) { return e.ammoCost }
        guard let lot = allLots.first(where: { $0.id == line.lotID }), let r = line.rounds, r > 0 else { return 0 }
        return (Decimal(r) * lot.costPerRound).roundedToCents()
    }

    private var problems: [String] {
        var out: [String] = []
        if lines.isEmpty { out.append("Add at least one firearm or caliber.") }
        if lines.contains(where: { $0.caliberID == nil }) { out.append("Pick a caliber for each row.") }
        if lines.contains(where: { $0.caliberID != nil && $0.lotID == nil && kept($0) == nil }) { out.append("Pick which ammo you used for each row.") }
        if lines.contains(where: { ($0.rounds ?? 0) <= 0 }) { out.append("Rounds must be a whole number above 0.") }
        for lot in allLots where requested(lot) > available(lot) {
            out.append("Only \(Formatters.rounds(available(lot))) rounds left in \(lot.product.isEmpty ? "that box" : lot.product).")
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tripID == nil ? "Log Range Trip" : "Edit Range Trip").font(.title3.weight(.semibold))
                Text("Pick the ammo you shot so the right box goes down and the cost is exact.").foregroundStyle(.secondary)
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
                    ForEach($lines) { $line in lineRow($line) }
                    Button("Add Another") { lines.append(Line()) }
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
                    Text(Formatters.money(lines.reduce(Decimal(0)) { $0 + cost($1) }, currency: currency)).font(.title2.weight(.semibold)).monospacedDigit()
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
        .frame(width: 760, height: 660)
        .onAppear(perform: load)
        .alert("Couldn't save trip", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func lineRow(_ line: Binding<Line>) -> some View {
        let l = line.wrappedValue
        let gun = firearms.first { $0.id == l.firearmID }
        let caliberOptions = gun.map { $0.sortedCalibers } ?? calibers
        let lotOptions = choices(for: l.caliberID)
        let lot = allLots.first { $0.id == l.lotID }
        let step = lot.flatMap { $0.roundsPerBox > 0 ? $0.roundsPerBox : nil } ?? 50
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Picker("Firearm", selection: line.firearmID) {
                    Text("No firearm").tag(UUID?.none)
                    ForEach(ownedFirearms) { Text($0.displayName).tag(Optional($0.id)) }
                }
                .labelsHidden()
                .frame(minWidth: 170)
                .onChange(of: l.firearmID) { _, new in
                    let cals = firearms.first { $0.id == new }?.sortedCalibers ?? []
                    if cals.count == 1 { line.wrappedValue.caliberID = cals[0].id }
                    else if let id = line.wrappedValue.caliberID, !cals.isEmpty, !cals.contains(where: { $0.id == id }) { line.wrappedValue.caliberID = nil }
                }
                Picker("Caliber", selection: line.caliberID) {
                    Text("Caliber…").tag(UUID?.none)
                    ForEach(caliberOptions) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden()
                .frame(width: 120)
                .onChange(of: l.caliberID) { _, new in
                    let options = choices(for: new)
                    if let id = line.wrappedValue.lotID, options.contains(where: { $0.id == id }) { return }
                    line.wrappedValue.lotID = options.count == 1 ? options[0].id : nil
                }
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
            if l.caliberID != nil {
                if let e = recorded(l), lotOptions.isEmpty {
                    LabeledContent("Ammo used", value: kept(l) != nil ? "As recorded" : "None left of this caliber")
                    if kept(l) == nil { recordedHint(e) }
                } else if lotOptions.isEmpty {
                    Text("No ammo of this caliber is logged. Log a purchase first.").font(.caption).foregroundStyle(.red)
                } else {
                    Picker("Ammo used", selection: line.lotID) {
                        Text(kept(l) != nil ? "As recorded" : "Choose which ammo…").tag(UUID?.none)
                        ForEach(lotOptions) { Text(lotLabel($0)).tag(Optional($0.id)) }
                    }
                    if let e = recorded(l), l.lotID == nil, kept(l) == nil { recordedHint(e) }
                }
            }
            if let e = kept(l) {
                Text("\((e.draws ?? []).contains { $0.lot == nil } ? "That purchase was deleted" : "Used more than one purchase") · keeps its cost of \(Formatters.money(e.ammoCost, currency: currency))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let lot {
                let left = available(lot) - requested(lot)
                Text(left >= 0 ? "\(Formatters.rounds(left)) left in this box after · costs \(Formatters.money(cost(l), currency: currency))"
                               : "\(Formatters.rounds(-left)) more than this box has")
                    .font(.caption)
                    .foregroundStyle(left < 0 ? Color.red : Color.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func recordedHint(_ e: RangeTripEntry) -> some View {
        Text("To keep the ammo recorded for this row, set it back to \(Formatters.rounds(e.rounds)) rounds of \(e.caliber?.name ?? "its caliber").")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let t = existing {
            date = t.date; location = t.location; notes = t.notes
            lines = (t.entries ?? []).sorted { $0.createdAt < $1.createdAt }.map {
                Line(firearmID: $0.firearm?.id, caliberID: $0.caliber?.id, lotID: $0.chosenLot?.id, roundsText: "\($0.rounds)",
                     recordedID: $0.chosenLot == nil ? $0.id : nil)
            }
        } else if !prefillLines.isEmpty {
            lines = prefillLines.compactMap { p in
                guard let g = firearms.first(where: { $0.displayName.hasPrefix(p.firearmName) }), let c = g.sortedCalibers.first else { return nil }
                return Line(firearmID: g.id, caliberID: c.id, lotID: choices(for: c.id).last?.id, roundsText: "\(p.rounds)")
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
            return TripLine(firearm: firearms.first { $0.id == l.firearmID }, caliber: c, rounds: r, lot: allLots.first { $0.id == l.lotID }, keeping: kept(l))
        }
        do {
            ArmoryLog.library.notice("Saving range trip \(tripID?.uuidString ?? "new", privacy: .public), \(tripLines.count, privacy: .public) rows")
            try RangeTripEditor.save(trip, lines: tripLines, in: context)
            trip.date = date
            trip.location = location.trimmingCharacters(in: .whitespaces)
            trip.notes = notes
            context.saveOrAlert()
            state.selectedTripID = trip.id
            dismiss()
        } catch let InventoryError.insufficientRounds(name, available, _) {
            error = "Only \(Formatters.rounds(available)) rounds left in \(name)."
        } catch {
            ArmoryLog.library.error("Saving range trip: failed (\(ArmoryLog.code(error), privacy: .public))")
            self.error = error.localizedDescription
        }
    }

    private func addToWishlist(_ c: Caliber) {
        let w = WishlistItem()
        w.kind = .ammo
        w.name = "\(c.name) ammo"
        w.currency = currency
        context.insert(w)
        context.saveOrAlert()
        wishlisted.insert(c.id)
    }
}
