import ArmoryKit
import SwiftData
import SwiftUI

struct FirearmDetailView: View {
    @Bindable var firearm: Firearm
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var editingValue = false
    @State private var valueText = ""
    @State private var showingSold = false
    @State private var editingPrice = false
    @State private var pendingDelete: Firearm?

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if firearm.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                    detailsCard
                    costCard
                    ammoCard
                    roundsCard
                    magazinesCard
                    gearCard
                    Card(title: "Receipts & documents") {
                        DocumentList(documents: firearm.documents) { $0.firearm = firearm }
                    }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItemGroup {
                Button("Edit") { state.sheet = .editFirearm(firearm.id) }
                Menu {
                    if firearm.status == .owned {
                        Button("Mark as Sold…") { showingSold = true }
                    } else {
                        Button("Mark as Owned") { firearm.status = .owned; firearm.soldDate = nil; firearm.soldPrice = nil; context.saveOrAlert() }
                    }
                    Divider()
                    Button("Delete Firearm…", role: .destructive) { pendingDelete = firearm }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingSold) { MarkSoldSheet(firearm: firearm) }
        .sheet(isPresented: $editingPrice) { FirearmPriceSheet(firearm: firearm) }
        .confirmDelete(firearm: $pendingDelete) { g in
            state.selectedFirearmID = nil
            ArmoryLog.library.notice("Deleting firearm \(g.id, privacy: .public)")
            context.delete(g)
            context.saveOrAlert()
        }
    }

    /// Photos beside the name when there's room, otherwise above it.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 22) {
                PhotoGallery(firearm: firearm)
                titleBlock.frame(minWidth: 260, alignment: .leading)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 14) {
                PhotoGallery(firearm: firearm)
                titleBlock
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(firearm.displayName).font(.system(size: 26, weight: .bold)).lineLimit(2)
            if !firearm.nickname.isEmpty {
                Text("\(firearm.make) \(firearm.model)").foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { chips }
                VStack(alignment: .leading, spacing: 6) { chips }
            }
            Text(acquiredLine).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var chips: some View {
        ForEach(firearm.sortedCalibers) { Chip(text: $0.name) }
        Chip(text: firearm.action.displayName)
        Chip(text: firearm.classification.displayName, tint: firearm.classification == .nonRestricted ? .green : .orange)
        if firearm.status == .sold { Chip(text: "Sold", tint: .secondary) }
    }

    private var acquiredLine: String {
        var parts: [String] = []
        if let d = firearm.acquiredDate { parts.append("Acquired \(d.formatted(date: .long, time: .omitted))") }
        if !firearm.acquiredFrom.isEmpty { parts.append(firearm.acquiredFrom) }
        if firearm.status == .sold, let d = firearm.soldDate {
            parts.append("Sold \(d.formatted(date: .abbreviated, time: .omitted))" + (firearm.soldPrice.map { " for \(Formatters.money($0, currency: currency))" } ?? ""))
        }
        return parts.isEmpty ? "No purchase details yet" : parts.joined(separator: " · ")
    }

    private var detailsCard: some View {
        Card(title: "Details") {
            SerialNumberRow(serial: firearm.serialNumber)
            Divider()
            detailRow("Make", firearm.make)
            detailRow("Model", firearm.model)
            detailRow("Type", firearm.type.displayName)
            detailRow("Year made", firearm.yearMade.map(String.init) ?? "")
            detailRow("Barrel", firearm.barrelLength)
            detailRow("Condition", firearm.condition)
            detailRow("Storage", firearm.storageLocation)
            if !firearm.notes.isEmpty {
                Divider()
                Text("Notes").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(firearm.notes).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private func detailRow(_ label: String, _ value: String) -> some View {
        LabeledContent(label) { Text(value.isEmpty ? "—" : value).foregroundStyle(value.isEmpty ? .tertiary : .primary) }
    }

    private var costCard: some View {
        Card(title: "Cost & value") {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Paid").foregroundStyle(.secondary)
                    Text(firearm.cost.map { Formatters.money($0.total, currency: currency) } ?? "—").font(.title2.weight(.semibold))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Est. value").foregroundStyle(.secondary)
                    Text(firearm.estimatedValue.map { Formatters.money($0, currency: currency) } ?? "Not set").font(.title2.weight(.semibold))
                }
            }
            if let cost = firearm.cost, !cost.taxLines.isEmpty {
                Text("Includes \(Formatters.money(cost.taxTotal, currency: currency)) tax" + (cost.currency != currency ? " · bought in \(cost.currency)" : ""))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let updated = firearm.valueUpdatedAt {
                Text("Value updated \(updated.formatted(.relative(presentation: .named)))").font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Button("Edit Price Paid…") { editingPrice = true }
                Button("Update Value…") {
                    valueText = firearm.estimatedValue.map(Formatters.plainNumber) ?? ""
                    editingValue = true
                }
                .popover(isPresented: $editingValue, arrowEdge: .bottom) { valuePopover }
            }
        }
    }

    private var valuePopover: some View {
        let parsed = MoneyParser.parse(valueText, locale: .current)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Estimated value").font(.headline)
            TextField("Value", text: $valueText, prompt: Text("0.00"))
                .frame(width: 180)
                .onSubmit(saveValue)
            if !valueText.isEmpty && parsed == nil {
                Text("Enter an amount like 950.").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Button("Clear") { firearm.estimatedValue = nil; firearm.valueUpdatedAt = nil; context.saveOrAlert(); editingValue = false }
                Spacer()
                Button("Save", action: saveValue).keyboardShortcut(.defaultAction).disabled(parsed == nil)
            }
        }
        .padding(16)
    }

    private func saveValue() {
        guard let v = MoneyParser.parse(valueText, locale: .current) else { return }
        firearm.estimatedValue = v
        firearm.valueUpdatedAt = .now
        context.saveOrAlert()
        editingValue = false
    }

    private var ammoCard: some View {
        let cals = firearm.sortedCalibers
        let rounds = cals.reduce(0) { $0 + $1.roundsOnHand }
        let target = cals.reduce(0) { $0 + $1.targetRounds }
        let value = cals.flatMap { $0.lots ?? [] }.reduce(Decimal(0)) { $0 + $1.remainingValue }
        return Card(title: "Ammo that fits") {
            if cals.isEmpty {
                Text("No caliber set.").foregroundStyle(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Formatters.rounds(rounds)).font(.title2.weight(.semibold))
                    Text("rounds of \(cals.map(\.name).joined(separator: ", "))").foregroundStyle(.secondary)
                }
                if target > 0 {
                    StockBar(fraction: min(Double(rounds) / Double(target), 1), color: rounds < target ? .orange : CaliberPalette.color(cals[0].colorIndex))
                    Text("Target \(Formatters.rounds(target))").font(.caption).foregroundStyle(.secondary)
                }
                Text(rounds > 0 ? "Avg \(Formatters.perRound(value / Decimal(rounds), currency: currency)) per round · \(Formatters.money(value, currency: currency)) total" : "None on hand")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Show \(cals[0].name)") { state.selection = .caliber(cals[0].id) }.buttonStyle(.link)
            }
        }
    }

    private var gearCard: some View {
        let all = firearm.gear ?? []
        let items = all.filter { !$0.isMagazine }.sorted { $0.name < $1.name }
        let total = all.reduce(Decimal(0)) { $0 + $1.currentValue }
        return Card(title: "Gear on this firearm") {
            if items.isEmpty {
                Text("Scopes, red dots, magazines and the like.").foregroundStyle(.secondary)
            }
            ForEach(items) { g in
                HStack {
                    Button(g.name.isEmpty ? "Gear" : g.name) { state.show(gear: g.id) }.buttonStyle(.link).lineLimit(1)
                    Spacer()
                    Text(Formatters.money(g.currentValue, currency: currency)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if !all.isEmpty {
                Divider()
                HStack {
                    Text("With gear and magazines").fontWeight(.semibold)
                    Spacer()
                    Text(Formatters.money((firearm.estimatedValue ?? firearm.paidTotal) + total, currency: currency)).fontWeight(.semibold).monospacedDigit()
                }
            }
            Button("Add Gear…") { state.sheet = .purchase(.gear, PurchasePrefill(firearmID: firearm.id)) }.controlSize(.small)
        }
    }

    private var magazinesCard: some View {
        let mags = (firearm.gear ?? []).filter(\.isMagazine).sorted { ($0.includedWithFirearm ? 0 : 1, $0.name) < ($1.includedWithFirearm ? 0 : 1, $1.name) }
        let count = mags.reduce(0) { $0 + $1.quantity }
        let spent = mags.reduce(Decimal(0)) { $0 + $1.paidTotal }
        return Card(title: "Magazines") {
            if mags.isEmpty {
                Text("Record the magazines that came with it and any you bought.").foregroundStyle(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(count)").font(.title2.weight(.semibold))
                    Text("magazine\(count == 1 ? "" : "s") · \(Formatters.money(spent, currency: currency)) spent on extras").foregroundStyle(.secondary)
                }
            }
            ForEach(mags) { m in
                HStack(alignment: .firstTextBaseline) {
                    Button(m.name.isEmpty ? "Magazines" : m.name) { state.show(gear: m.id) }.buttonStyle(.link).lineLimit(1)
                    Text("\(m.quantity)×\(m.capacity.map { " \($0)-rd" } ?? "")").foregroundStyle(.secondary)
                    Spacer()
                    if m.includedWithFirearm {
                        Text("Came with it").foregroundStyle(.secondary)
                    } else {
                        Text(m.pricePerItem.map { "\(Formatters.money($0, currency: currency)) each" } ?? "No price").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            Button("Add Magazines…") {
                state.sheet = .purchase(.gear, PurchasePrefill(firearmID: firearm.id, category: "Magazines"))
            }
            .controlSize(.small)
        }
    }

    private var roundsCard: some View {
        let entries = firearm.tripEntries ?? []
        let cost = entries.reduce(Decimal(0)) { $0 + $1.ammoCost }
        let trips = Set(entries.compactMap { $0.trip?.id }).count
        let last = entries.compactMap { $0.trip?.date }.max()
        return Card(title: "Round count") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Formatters.rounds(firearm.roundsFired)).font(.title2.weight(.semibold))
                Text("fired across \(trips) trip\(trips == 1 ? "" : "s")").foregroundStyle(.secondary)
            }
            Text(last.map { "Last out \($0.formatted(date: .abbreviated, time: .omitted)) · ammo cost so far \(Formatters.money(cost, currency: currency))" } ?? "Not taken to the range yet")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct Chip: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .foregroundStyle(tint == .secondary ? Color.primary : tint)
            .background((tint == .secondary ? Color.secondary : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct MarkSoldSheet: View {
    @Bindable var firearm: Firearm
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var date = Date.now
    @State private var priceText = ""

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if firearm.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Mark \(firearm.displayName) as Sold").font(.title3.weight(.semibold)).padding([.horizontal, .top], 20)
            Form {
                DatePicker("Date sold", selection: $date, displayedComponents: .date)
                TextField("Sold for", text: $priceText, prompt: Text("Optional"))
                Text("Sold firearms leave your totals but keep their history.").font(.caption).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Mark as Sold") {
                    firearm.status = .sold
                    firearm.soldDate = date
                    firearm.soldPrice = MoneyParser.parse(priceText, locale: .current)
                    context.saveOrAlert()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!priceText.isEmpty && MoneyParser.parse(priceText, locale: .current) == nil)
            }
            .padding(20)
        }
        .frame(width: 400)
    }
}

/// Change what was paid for a firearm without going through the whole edit form.
struct FirearmPriceSheet: View {
    @Bindable var firearm: Firearm
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency
    @State private var cost = CostEntry()
    @State private var initialCost = CostEntry()
    @State private var loaded = false

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if firearm.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        let result = cost.evaluate(home: home, presets: presets)
        VStack(alignment: .leading, spacing: 0) {
            Text("Price Paid for \(firearm.displayName)").font(.title3.weight(.semibold)).padding([.horizontal, .top], 20)
            Form {
                CostEntryFields(entry: $cost, home: home, presets: presets)
                if let b = result.breakdown {
                    LabeledContent("Total paid") { Text(Formatters.money(b.total, currency: home)).fontWeight(.semibold) }
                } else {
                    Text("Leave the price empty if you don't know it.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    if cost != initialCost { firearm.cost = result.breakdown }
                    context.saveOrAlert()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!result.isValid)
            }
            .padding(20)
        }
        .frame(width: 480)
        .moneyDefaults { home, rate, presetID in
            guard !loaded else { return }
            loaded = true
            cost = CostEntry.from(firearm.cost, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
            // Show the total actually paid, so it matches "Paid" on the card.
            if let c = firearm.cost, c.currency.uppercased() == home.uppercased(), !c.taxLines.isEmpty, cost.taxPresetID != nil {
                cost.taxIncluded = true
                cost.priceText = Formatters.plainNumber(c.total)
            }
            initialCost = cost
        }
    }
}
