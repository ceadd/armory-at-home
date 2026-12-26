import ArmoryKit
import SwiftData
import SwiftUI

enum GearCategories {
    static let suggested = ["Optics", "Red dot", "Magazines", "Grip", "Stock", "Sling", "Light", "Bipod", "Case", "Holster", "Cleaning", "Other"]
}

struct GearSection: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \GearItem.name) private var items: [GearItem]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var pendingDelete: GearItem?

    private var visible: [GearItem] {
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return items }
        return items.filter { g in
            [g.name, g.category, g.store, g.notes, g.firearm?.displayName ?? ""].contains { $0.lowercased().contains(q) }
        }
    }

    private var groups: [(category: String, items: [GearItem])] {
        Dictionary(grouping: visible) { $0.category.isEmpty ? "Other" : $0.category }
            .map { ($0.key, $0.value) }
            .sorted { $0.category.localizedStandardCompare($1.category) == .orderedAscending }
    }

    var body: some View {
        @Bindable var state = state
        ResizableColumns(key: "gear", ideal: 340, min: 260, max: 460, otherMin: 420) {
            VStack(spacing: 0) {
                HStack {
                    let total = items.reduce(Decimal(0)) { $0 + $1.currentValue }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Formatters.money(total, currency: currency)).font(.headline).monospacedDigit()
                        Text("value of \(items.count) item\(items.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { state.sheet = .purchase(.gear, nil) } label: { Label("Add Gear", systemImage: "plus") }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                Divider()
                List(selection: $state.selectedGearID) {
                    ForEach(groups, id: \.category) { group in
                        Section(group.category) {
                            ForEach(group.items) { g in
                                row(g).tag(g.id)
                                    .contextMenu {
                                        Button("Edit…") { state.sheet = .editPurchase(.gear, g.id) }
                                        Divider()
                                        Button("Delete…", role: .destructive) { pendingDelete = g }
                                    }
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .onDeleteCommand {
                    if let id = state.selectedGearID, let g = items.first(where: { $0.id == id }) { pendingDelete = g }
                }
            }
        } trailing: {
            Group {
                if let id = state.selectedGearID, let g = items.first(where: { $0.id == id }) {
                    GearDetailView(item: g) { pendingDelete = g }.id(g.id)
                } else if items.isEmpty {
                    EmptyStateView(title: "No gear yet", systemImage: "wrench.and.screwdriver",
                                   message: "Scopes, red dots, magazines, grips, stocks — log them to see what your gear is worth.",
                                   actionTitle: "Add Gear") { state.sheet = .purchase(.gear, nil) }
                } else {
                    EmptyStateView(title: "Select gear", systemImage: "wrench.and.screwdriver", message: "Pick an item to see its details.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Gear")
        .onAppear { if state.selectedGearID == nil { state.selectedGearID = groups.first?.items.first?.id } }
        .confirmationDialog("Delete \(pendingDelete?.name ?? "this item")?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { g in
            Button("Delete", role: .destructive) {
                if state.selectedGearID == g.id { state.selectedGearID = nil }
                ArmoryLog.library.notice("Deleting gear \(g.id, privacy: .public)")
                context.delete(g)
                context.saveOrAlert()
                pendingDelete = nil
            }
        } message: { _ in Text("Its receipts are deleted too.") }
    }

    private func subtitle(_ g: GearItem) -> String {
        var parts: [String] = []
        if g.quantity > 1 || g.isMagazine { parts.append("\(g.quantity)×\(g.capacity.map { " \($0)-rd" } ?? "")") }
        if let each = g.pricePerItem, g.quantity > 1 { parts.append("\(Formatters.money(each, currency: currency)) each") }
        parts.append(g.firearm.map { "\(g.includedWithFirearm ? "Came with" : "On") \($0.displayName)" } ?? "Not on a firearm")
        return parts.joined(separator: " · ")
    }

    private func row(_ g: GearItem) -> some View {
        HStack(spacing: 12) {
            AttachmentImage(data: g.photos.first?.thumbnail, placeholder: "wrench.and.screwdriver")
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(g.name.isEmpty ? "Gear" : g.name).fontWeight(.semibold).lineLimit(1)
                Text(subtitle(g)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(g.includedWithFirearm ? "Came with it" : Formatters.money(g.currentValue, currency: currency))
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

struct GearDetailView: View {
    @Bindable var item: GearItem
    var onDelete: () -> Void
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var editingValue = false
    @State private var valueText = ""

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if item.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name.isEmpty ? "Gear" : item.name).font(.system(size: 26, weight: .bold))
                    HStack(spacing: 6) {
                        if !item.category.isEmpty { Chip(text: item.category) }
                        if let g = item.firearm {
                            Button { state.show(firearm: g.id) } label: { Chip(text: "On \(g.displayName)", tint: .accentColor) }
                                .buttonStyle(.plain)
                        }
                    }
                    Text("Bought \(item.purchaseDate.formatted(date: .long, time: .omitted))\(item.store.isEmpty ? "" : " · \(item.store)")")
                        .foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                    if item.isMagazine || item.quantity > 1 {
                        Card(title: item.isMagazine ? "Magazines" : "Quantity") {
                            LabeledContent("How many", value: "\(item.quantity)")
                            if let c = item.capacity { LabeledContent("Capacity", value: "\(c) rounds") }
                            if item.includedWithFirearm {
                                LabeledContent("Cost", value: "Came with the firearm")
                            } else if let each = item.pricePerItem {
                                LabeledContent("Price each", value: Formatters.money(each, currency: currency))
                            }
                        }
                    }
                    Card(title: "Cost & value") {
                        HStack(spacing: 24) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Paid").foregroundStyle(.secondary)
                                Text(item.includedWithFirearm ? "Included" : (item.cost.map { Formatters.money($0.total, currency: currency) } ?? "—")).font(.title2.weight(.semibold))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Est. value").foregroundStyle(.secondary)
                                Text(item.estimatedValue.map { Formatters.money($0, currency: currency) } ?? "Same as paid").font(.title2.weight(.semibold))
                            }
                        }
                        if let c = item.cost, !c.taxLines.isEmpty {
                            Text("Includes \(Formatters.money(c.taxTotal, currency: currency)) tax").font(.callout).foregroundStyle(.secondary)
                        }
                        Button("Update Value…") {
                            valueText = item.estimatedValue.map(Formatters.plainNumber) ?? ""
                            editingValue = true
                        }
                        .popover(isPresented: $editingValue, arrowEdge: .bottom) { valuePopover }
                    }
                    Card(title: "Receipts & documents") {
                        DocumentList(documents: item.documents + item.photos) { $0.gear = item }
                    }
                    if !item.notes.isEmpty {
                        Card(title: "Notes") { Text(item.notes).textSelection(.enabled) }
                    }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Delete…", role: .destructive, action: onDelete)
                Spacer()
                Button("Edit…") { state.sheet = .editPurchase(.gear, item.id) }
            }
            .padding(12)
            .background(.bar)
        }
    }

    private var valuePopover: some View {
        let parsed = MoneyParser.parse(valueText, locale: .current)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Estimated value").font(.headline)
            TextField("Value", text: $valueText, prompt: Text("0.00")).frame(width: 180).onSubmit(saveValue)
            if !valueText.isEmpty && parsed == nil {
                Text("Enter an amount like 250.").font(.caption).foregroundStyle(.red)
            }
            HStack {
                Button("Clear") { item.estimatedValue = nil; item.valueUpdatedAt = nil; context.saveOrAlert(); editingValue = false }
                Spacer()
                Button("Save", action: saveValue).keyboardShortcut(.defaultAction).disabled(parsed == nil)
            }
        }
        .padding(16)
    }

    private func saveValue() {
        guard let v = MoneyParser.parse(valueText, locale: .current) else { return }
        item.estimatedValue = v
        item.valueUpdatedAt = .now
        context.saveOrAlert()
        editingValue = false
    }
}
