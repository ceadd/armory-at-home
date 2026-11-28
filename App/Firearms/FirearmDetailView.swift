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
    @State private var pendingDelete: Firearm?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                    detailsCard
                    costCard
                    ammoCard
                    roundsCard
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
        .confirmDelete(firearm: $pendingDelete) { g in
            state.selectedFirearmID = nil
            context.delete(g)
            context.saveOrAlert()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 22) {
            PhotoGallery(firearm: firearm)
            VStack(alignment: .leading, spacing: 8) {
                Text(firearm.displayName).font(.system(size: 26, weight: .bold))
                if !firearm.nickname.isEmpty {
                    Text("\(firearm.make) \(firearm.model)").foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    ForEach(firearm.sortedCalibers) { Chip(text: $0.name) }
                    Chip(text: firearm.action.displayName)
                    Chip(text: firearm.classification.displayName,
                         tint: firearm.classification == .nonRestricted ? .green : .orange)
                    if firearm.status == .sold { Chip(text: "Sold", tint: .secondary) }
                }
                Text(acquiredLine).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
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
            Button("Update Value…") {
                valueText = firearm.estimatedValue.map(Formatters.plainNumber) ?? ""
                editingValue = true
            }
            .popover(isPresented: $editingValue, arrowEdge: .bottom) { valuePopover }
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
        let items = (firearm.gear ?? []).sorted { $0.name < $1.name }
        let total = items.reduce(Decimal(0)) { $0 + $1.currentValue }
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
            if !items.isEmpty {
                Divider()
                HStack {
                    Text("With gear").fontWeight(.semibold)
                    Spacer()
                    Text(Formatters.money((firearm.estimatedValue ?? firearm.paidTotal) + total, currency: currency)).fontWeight(.semibold).monospacedDigit()
                }
            }
            Button("Add Gear…") { state.sheet = .purchase(.gear, PurchasePrefill(firearmID: firearm.id)) }.controlSize(.small)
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
