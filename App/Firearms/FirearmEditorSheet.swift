import ArmoryKit
import SwiftData
import SwiftUI

struct FirearmEditorSheet: View {
    let firearmID: UUID?
    var wishlistItemID: UUID?
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var firearms: [Firearm]
    @Query private var allCalibers: [Caliber]
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @Query private var wishlist: [WishlistItem]
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency

    @State private var make = ""
    @State private var model = ""
    @State private var nickname = ""
    @State private var type: FirearmType = .rifle
    @State private var action: FirearmAction = .boltAction
    @State private var caliberIDs: Set<UUID> = []
    @State private var serial = ""
    @State private var classification: Classification = .nonRestricted
    @State private var barrel = ""
    @State private var yearText = ""
    @State private var condition = ""
    @State private var storage = ""
    @State private var hasAcquiredDate = true
    @State private var acquiredDate = Date.now
    @State private var acquiredFrom = ""
    @State private var cost = CostEntry()
    @State private var initialCost = CostEntry()
    @State private var valueText = ""
    @State private var initialValueText = ""
    @State private var notes = ""
    @State private var loaded = false
    @State private var addingCaliber = false

    private var existing: Firearm? { firearms.first { $0.id == firearmID } }
    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    private var costResult: CostEntry.Result { cost.evaluate(home: home, presets: presets) }
    private var valueValid: Bool { valueText.trimmingCharacters(in: .whitespaces).isEmpty || MoneyParser.parse(valueText, locale: .current) != nil }
    private var nameMissing: Bool { make.trimmingCharacters(in: .whitespaces).isEmpty && model.trimmingCharacters(in: .whitespaces).isEmpty }
    private var year: Int? { Int(yearText.trimmingCharacters(in: .whitespaces)) }
    private var yearValid: Bool {
        yearText.trimmingCharacters(in: .whitespaces).isEmpty || (year.map { $0 >= 1700 && $0 <= Calendar.current.component(.year, from: .now) } ?? false)
    }
    private var canSave: Bool { !nameMissing && !caliberIDs.isEmpty && costResult.isValid && valueValid && yearValid }

    var body: some View {
        VStack(spacing: 0) {
            Text(firearmID == nil ? "Add Firearm" : "Edit Firearm")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 20)
            Form {
                Section("Firearm") {
                    TextField("Make", text: $make, prompt: Text("e.g. Ruger"))
                    TextField("Model", text: $model, prompt: Text("e.g. 10/22 Carbine"))
                    TextField("Nickname", text: $nickname, prompt: Text("Optional"))
                    Picker("Type", selection: $type) { ForEach(FirearmType.allCases) { Text($0.displayName).tag($0) } }
                    Picker("Action", selection: $action) { ForEach(FirearmAction.allCases) { Text($0.displayName).tag($0) } }
                    if nameMissing && loaded {
                        Text("Enter a make or model.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Purchase") {
                    Toggle("I know when I got it", isOn: $hasAcquiredDate)
                    if hasAcquiredDate {
                        DatePicker("Acquired", selection: $acquiredDate, displayedComponents: .date)
                    }
                    TextField("Bought from", text: $acquiredFrom, prompt: Text("Store or person"))
                    CostEntryFields(entry: $cost, home: home, presets: presets)
                    if let b = costResult.breakdown {
                        LabeledContent("Total paid") {
                            Text(Formatters.money(b.total, currency: home)).fontWeight(.semibold)
                        }
                    }
                }
                Section {
                    TextField("Estimated value", text: $valueText, prompt: Text("What it would sell for today"))
                    if !valueValid { Text("Enter an amount like 950.").font(.caption).foregroundStyle(.red) }
                } header: {
                    Text("Value")
                } footer: {
                    Text("Leave empty if you're not sure — it will count at what you paid.").foregroundStyle(.secondary)
                }
                Section {
                    if calibers.isEmpty {
                        Text("No calibers yet.").foregroundStyle(.secondary)
                    }
                    ForEach(calibers) { c in
                        Toggle(isOn: Binding(get: { caliberIDs.contains(c.id) }, set: { on in
                            if on { caliberIDs.insert(c.id) } else { caliberIDs.remove(c.id) }
                        })) {
                            HStack(spacing: 6) {
                                Circle().fill(CaliberPalette.color(c.colorIndex)).frame(width: 8, height: 8)
                                Text(c.name)
                            }
                        }
                    }
                    Button("New Caliber…") { addingCaliber = true }
                } header: {
                    Text("Caliber")
                } footer: {
                    if caliberIDs.isEmpty { Text("Pick at least one caliber.").foregroundStyle(.secondary) }
                }
                Section("Details") {
                    TextField("Serial number", text: $serial)
                    Picker("Classification", selection: $classification) {
                        ForEach(Classification.allCases) { Text($0.displayName).tag($0) }
                    }
                    TextField("Year made", text: $yearText, prompt: Text("If known, e.g. 1944"))
                    if !yearValid { Text("Enter a year like 1944.").font(.caption).foregroundStyle(.red) }
                    TextField("Barrel length", text: $barrel, prompt: Text("e.g. 18.5 in"))
                    TextField("Condition", text: $condition, prompt: Text("e.g. New, Very good"))
                    TextField("Storage location", text: $storage, prompt: Text("e.g. Safe A"))
                }
                Section("Notes") {
                    TextEditor(text: $notes).frame(minHeight: 70)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(firearmID == nil ? "Add Firearm" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(20)
        }
        .frame(width: 560, height: 720)
        .moneyDefaults { home, rate, presetID in load(home: home, rate: rate, presetID: presetID) }
        .sheet(isPresented: $addingCaliber) {
            CaliberEditorSheet(caliberID: nil) { caliberIDs.insert($0.id) }
        }
    }

    private func load(home: String, rate: String, presetID: UUID?) {
        guard !loaded else { return }
        if let g = existing {
            make = g.make; model = g.model; nickname = g.nickname; type = g.type; action = g.action
            caliberIDs = Set((g.calibers ?? []).map(\.id)); serial = g.serialNumber; classification = g.classification
            barrel = g.barrelLength; condition = g.condition; storage = g.storageLocation
            yearText = g.yearMade.map(String.init) ?? ""
            hasAcquiredDate = g.acquiredDate != nil; acquiredDate = g.acquiredDate ?? .now; acquiredFrom = g.acquiredFrom
            valueText = g.estimatedValue.map(Formatters.plainNumber) ?? ""
            notes = g.notes
        }
        cost = CostEntry.from(existing?.cost, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
        if existing == nil, let w = wishlist.first(where: { $0.id == wishlistItemID }) {
            model = w.name
            cost.priceText = Formatters.plainNumber(w.price)
            cost.currency = w.currency
            if w.currency != home { cost.rateText = Formatters.plainNumber(w.exchangeRate) }
            cost.taxPresetID = w.taxPresetID
            notes = w.notes
        }
        initialCost = cost
        initialValueText = valueText
        loaded = true
    }

    private func save() {
        ArmoryLog.library.notice("Saving firearm \(firearmID?.uuidString ?? "new", privacy: .public)")
        let g = existing ?? Firearm()
        g.make = make.trimmingCharacters(in: .whitespaces)
        g.model = model.trimmingCharacters(in: .whitespaces)
        g.nickname = nickname.trimmingCharacters(in: .whitespaces)
        g.type = type; g.action = action
        g.serialNumber = serial.trimmingCharacters(in: .whitespaces)
        g.classification = classification
        g.barrelLength = barrel; g.condition = condition; g.storageLocation = storage
        g.yearMade = year
        g.acquiredDate = hasAcquiredDate ? acquiredDate : nil
        g.acquiredFrom = acquiredFrom
        if existing == nil || cost != initialCost {
            g.cost = costResult.breakdown
        }
        if valueText != initialValueText {
            g.estimatedValue = MoneyParser.parse(valueText, locale: .current)
            g.valueUpdatedAt = g.estimatedValue == nil ? nil : .now
        }
        g.notes = notes
        if existing == nil { context.insert(g) }
        g.calibers = allCalibers.filter { caliberIDs.contains($0.id) }
        if let w = wishlist.first(where: { $0.id == wishlistItemID }) { ArmoryLog.library.notice("Deleting wishlist item \(w.id, privacy: .public) (bought)"); context.delete(w) }
        context.saveOrAlert()
        if existing == nil { state.show(firearm: g.id) }
        dismiss()
    }
}
