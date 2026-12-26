import ArmoryKit
import SwiftData
import SwiftUI

/// Log (or edit) an ammo or gear purchase. Firearm purchases use the firearm form.
struct PurchaseSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allCalibers: [Caliber]
    @Query private var firearms: [Firearm]
    @Query private var lots: [AmmoLot]
    @Query private var gearItems: [GearItem]
    @Query private var wishlist: [WishlistItem]
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency

    @State private var kind: PurchaseKind
    private let prefill: PurchasePrefill?
    private let editingID: UUID?

    @State private var caliberID: UUID?
    @State private var product = ""
    @State private var bulletWeight = ""
    @State private var ammoType: AmmoType = .fmj
    @State private var boxesText = "1"
    @State private var perBoxText = "50"
    @State private var partlyUsed = false
    @State private var leftText = ""
    @State private var initialLeftText = ""
    @State private var countReason: CountReason = .usedOffTrip
    @State private var gearName = ""
    @State private var gearCategory = ""
    @State private var gearFirearmID: UUID?
    @State private var gearQuantityText = "1"
    @State private var capacityText = ""
    @State private var cameWithFirearm = false
    @State private var date = Date.now
    @State private var store = ""
    @State private var notes = ""
    @State private var cost = CostEntry()
    @State private var initialCost = CostEntry()
    @State private var pending: [FileAttachment] = []
    @State private var importing = false
    @State private var addingCaliber = false
    @State private var saveError: String?
    @State private var loaded = false

    init(kind: PurchaseKind, prefill: PurchasePrefill? = nil, editingID: UUID? = nil) {
        _kind = State(initialValue: kind)
        self.prefill = prefill
        self.editingID = editingID
    }

    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    private var editingLot: AmmoLot? { kind == .ammo ? lots.first { $0.id == editingID } : nil }
    private var editingGear: GearItem? { kind == .gear ? gearItems.first { $0.id == editingID } : nil }
    private var isEditing: Bool { editingID != nil }
    private var boxes: Int? { CountParser.parse(boxesText) }
    private var perBox: Int? { CountParser.parse(perBoxText) }
    private var quantity: Int? {
        guard let b = boxes, let p = perBox, b > 0, p > 0 else { return nil }
        return CountParser.product(b, p)
    }
    /// Rounds still on hand for a new purchase that was partly used before it was added.
    private var roundsLeft: Int? {
        guard kind == .ammo else { return quantity }
        if let lot = editingLot {
            guard leftText != initialLeftText else { return lot.quantityRemaining }
            guard let q = quantity, let n = CountParser.parse(leftText), n >= 0, n <= q - lot.roundsOnTrips else { return nil }
            return n
        }
        guard partlyUsed else { return quantity }
        guard let q = quantity, let n = CountParser.parse(leftText), n >= 0, n <= q else { return nil }
        return n
    }
    private var isMagazine: Bool { kind == .gear && gearCategory.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Magazines") == .orderedSame }
    /// "Came with the firearm" only applies to magazines (the toggle is hidden for other categories).
    private var includedWithFirearm: Bool { isMagazine && cameWithFirearm }
    private var gearQuantity: Int? { CountParser.parse(gearQuantityText).flatMap { $0 > 0 ? $0 : nil } }
    private var capacity: Int? { CountParser.parse(capacityText).flatMap { $0 > 0 ? $0 : nil } }
    private var costResult: CostEntry.Result { cost.evaluate(home: home, presets: presets, required: true) }
    private var selectedCaliber: Caliber? { allCalibers.first { $0.id == caliberID } }
    private var categorySuggestions: [String] {
        let all = Array(Set(GearCategories.suggested + gearItems.map(\.category).filter { !$0.isEmpty })).sorted()
        return gearCategory.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(gearCategory) && $0 != gearCategory }
    }
    private var caliberLocked: Bool { !(editingLot?.canChangeCaliber ?? true) }

    private var canSave: Bool {
        let capacityOK = !isMagazine || capacityText.isEmpty || capacity != nil
        if includedWithFirearm {
            return capacityOK && !gearName.trimmingCharacters(in: .whitespaces).isEmpty && gearFirearmID != nil && gearQuantity != nil
        }
        guard costResult.isValid, costResult.breakdown != nil || (isEditing && cost == initialCost) else { return false }
        switch kind {
        case .ammo: return selectedCaliber != nil && quantity != nil && roundsLeft != nil
        case .gear:
            return !gearName.trimmingCharacters(in: .whitespaces).isEmpty && gearQuantity != nil
                && capacityOK
        case .firearm: return false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isEditing ? "Edit Purchase" : "Log a Purchase").font(.title3.weight(.semibold))
                Spacer()
                if !isEditing {
                    Picker("What did you buy?", selection: $kind) {
                        Text("Ammunition").tag(PurchaseKind.ammo)
                        Text("Firearm").tag(PurchaseKind.firearm)
                        Text("Gear").tag(PurchaseKind.gear)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding(20)
            Divider()
            HStack(spacing: 0) {
                form
                Divider()
                summary
            }
            Divider()
            footer
        }
        .frame(width: 860, height: 640)
        .moneyDefaults { home, rate, presetID in load(home: home, rate: rate, presetID: presetID) }
        .onChange(of: caliberID) { _, new in
            guard !isEditing, prefill?.ammoType == nil,
                  let last = allCalibers.first(where: { $0.id == new })?.lots?.max(by: { $0.purchaseDate < $1.purchaseDate }) else { return }
            ammoType = last.ammoType
            if bulletWeight.isEmpty { bulletWeight = last.bulletWeight }
        }
        .onChange(of: kind) { _, new in
            if new == .firearm { state.sheet = .editFirearm(nil) }
        }
        .sheet(isPresented: $addingCaliber) { CaliberEditorSheet(caliberID: nil) { caliberID = $0.id } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { addPending(urls) }
        }
        .alert("Couldn't save", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK") { saveError = nil }
        } message: { Text(saveError ?? "") }
    }

    @ViewBuilder private var form: some View {
        Form {
            if kind == .ammo {
                Section("Ammunition") {
                    Picker("Caliber", selection: $caliberID) {
                        Text("Choose…").tag(UUID?.none)
                        ForEach(calibers) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .disabled(caliberLocked)
                    if caliberLocked {
                        Text("Rounds from this purchase were used on range trips, so its caliber can't change.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("New Caliber…") { addingCaliber = true }
                    }
                    TextField("Product", text: $product, prompt: Text("e.g. Federal American Eagle 115 gr FMJ"))
                    TextField("Bullet weight", text: $bulletWeight, prompt: Text("e.g. 115 gr"))
                    Picker("Type", selection: $ammoType) { ForEach(AmmoType.allCases) { Text($0.displayName).tag($0) } }
                    LabeledContent("Quantity") {
                        HStack(spacing: 6) {
                            TextField("Boxes", text: $boxesText).labelsHidden().frame(width: 50).multilineTextAlignment(.trailing)
                            Text("boxes ×").foregroundStyle(.secondary)
                            TextField("Rounds per box", text: $perBoxText).labelsHidden().frame(width: 60).multilineTextAlignment(.trailing)
                            Text("= \(quantity.map { "\(Formatters.rounds($0)) rds" } ?? "—")").fontWeight(.semibold)
                        }
                    }
                    if quantity == nil {
                        Text("Enter whole numbers above 0 (for a loose count, use 1 box × the number of rounds).").font(.caption).foregroundStyle(.red)
                    }
                    if let lot = editingLot {
                        TextField("Rounds left now", text: $leftText)
                        if leftText != initialLeftText {
                            if let left = roundsLeft {
                                Picker("Why", selection: $countReason) {
                                    ForEach(CountReason.allCases) { Text($0.label).tag($0) }
                                }
                                Text("\(left < lot.quantityRemaining ? "−" : "+")\(Formatters.rounds(Swift.abs(left - lot.quantityRemaining))) rounds. Cost per round doesn't change.")
                                    .font(.caption).foregroundStyle(.secondary)
                            } else if let q = quantity {
                                Text("Enter 0 to \(Formatters.rounds(max(q - lot.roundsOnTrips, 0)))\(lot.roundsOnTrips > 0 ? " (range trips used \(Formatters.rounds(lot.roundsOnTrips)))" : "").")
                                    .font(.caption).foregroundStyle(.red)
                            }
                        } else if lot.roundsUsed > 0 {
                            Text("\(Formatters.rounds(lot.roundsUsed)) of \(Formatters.rounds(lot.quantityPurchased)) used so far.").font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        Toggle("Some of this has already been used", isOn: $partlyUsed)
                            .onChange(of: partlyUsed) { _, on in if on && leftText.isEmpty, let q = quantity { leftText = "\(q)" } }
                        if partlyUsed {
                            TextField("Rounds left now", text: $leftText, prompt: Text("Count what's left"))
                            if let q = quantity, let left = roundsLeft {
                                Text("\(Formatters.rounds(q - left)) already used. Cost per round still counts all \(Formatters.rounds(q)) rounds you paid for.")
                                    .font(.caption).foregroundStyle(.secondary)
                            } else if let q = quantity {
                                Text("Enter a whole number from 0 to \(Formatters.rounds(q)).").font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
                }
            } else {
                Section("Gear") {
                    TextField("Item", text: $gearName, prompt: Text("e.g. Scope, case, magazines"))
                    TextField("Category", text: $gearCategory, prompt: Text("e.g. Red dot, Magazines, Stock"))
                        .textInputSuggestions {
                            ForEach(categorySuggestions, id: \.self) { Text($0).textInputCompletion($0) }
                        }
                    Picker("For firearm", selection: $gearFirearmID) {
                        Text("None").tag(UUID?.none)
                        ForEach(firearms.filter { $0.status == .owned || $0.id == gearFirearmID }.sorted { $0.displayName < $1.displayName }) {
                            Text($0.displayName).tag(Optional($0.id))
                        }
                    }
                    TextField(isMagazine ? "How many magazines" : "Quantity", text: $gearQuantityText)
                    if gearQuantity == nil { Text("Enter a whole number above 0.").font(.caption).foregroundStyle(.red) }
                    if isMagazine {
                        TextField("Capacity (rounds)", text: $capacityText, prompt: Text("Optional, e.g. 15"))
                        if !capacityText.isEmpty && capacity == nil { Text("Enter a whole number.").font(.caption).foregroundStyle(.red) }
                        Toggle("Came with the firearm (no extra cost)", isOn: $cameWithFirearm)
                        if cameWithFirearm && gearFirearmID == nil {
                            Text("Choose which firearm it came with.").font(.caption).foregroundStyle(.red)
                        }
                    }
                }
            }
            if !includedWithFirearm {
                Section {
                    CostEntryFields(entry: $cost, home: home, presets: presets,
                                    priceLabel: kind == .gear && (gearQuantity ?? 1) > 1 ? "Price for all \(gearQuantity ?? 1) (before tax)" : "Shelf price (before tax)")
                    if kind == .gear, let q = gearQuantity, q > 1, let b = costResult.breakdown {
                        Text("\(Formatters.money((b.total / Decimal(q)).roundedToCents(), currency: home)) each, tax included").font(.caption).foregroundStyle(.secondary)
                    }
                } header: { Text("Price") }
            }
            Section("Where and when") {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                TextField("Store", text: $store, prompt: Text("Where you bought it"))
            }
            Section("Notes & receipt") {
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...4)
                ForEach(pending) { a in
                    Label(a.filename, systemImage: "paperclip")
                }
                Button("Attach Receipt…") { importing = true }
            }
        }
        .formStyle(.grouped)
        .dropDestination(for: URL.self) { urls, _ in addPending(urls); return true }
    }

    private var summary: some View {
        let b = costResult.breakdown
        var perRound: Decimal?
        var avg: Decimal?
        var after: (Int, Int, Int)?
        if kind == .ammo, let q = quantity, let c = selectedCaliber {
            if let b { perRound = b.total / Decimal(q) }
            let others = (c.lots ?? []).filter { $0.id != editingID }
            let rounds = others.reduce(0) { $0 + $1.quantityRemaining }
            let value = others.reduce(Decimal(0)) { $0 + $1.remainingValue }
            avg = rounds > 0 ? value / Decimal(rounds) : nil
            let added = isEditing ? 0 : (roundsLeft ?? q)
            after = (c.roundsOnHand + added, added, c.targetRounds)
        }
        return PurchaseSummaryPanel(breakdown: includedWithFirearm ? nil : b, currency: home, perRound: perRound, caliberName: selectedCaliber?.name,
                                    caliberAverage: avg, stockAfter: isEditing ? nil : after)
    }

    private var footer: some View {
        HStack {
            if prefill?.wishlistItemID == nil && !isEditing {
                Button("Save to Wishlist Instead") { saveToWishlist() }
                    .disabled(kind == .ammo ? product.isEmpty && selectedCaliber == nil : gearName.isEmpty)
            }
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button(isEditing ? "Save" : "Add to Inventory") { save() }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
        .padding(16)
    }

    // MARK: Load & save

    private func load(home: String, rate: String, presetID: UUID?) {
        guard !loaded else { return }
        loaded = true
        if let lot = editingLot {
            caliberID = lot.caliber?.id; product = lot.product; bulletWeight = lot.bulletWeight; ammoType = lot.ammoType
            if lot.roundsPerBox > 0 && lot.quantityPurchased % lot.roundsPerBox == 0 {
                boxesText = "\(lot.quantityPurchased / lot.roundsPerBox)"; perBoxText = "\(lot.roundsPerBox)"
            } else {
                boxesText = "1"; perBoxText = "\(lot.quantityPurchased)"
            }
            date = lot.purchaseDate; store = lot.store; notes = lot.notes
            leftText = "\(lot.quantityRemaining)"; initialLeftText = leftText
            cost = CostEntry.from(lot.cost, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
        } else if let g = editingGear {
            gearName = g.name; gearCategory = g.category; gearFirearmID = g.firearm?.id
            gearQuantityText = "\(g.quantity)"; capacityText = g.capacity.map { "\($0)" } ?? ""; cameWithFirearm = g.includedWithFirearm
            date = g.purchaseDate; store = g.store; notes = g.notes
            cost = CostEntry.from(g.cost, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
        } else {
            cost = CostEntry.from(nil, home: home, defaultRate: rate, defaultPresetID: presetID, presets: presets)
            if let p = prefill {
                caliberID = p.caliberID
                gearFirearmID = p.firearmID
                if let c = p.category { gearCategory = c }
                if kind == .ammo { product = p.product } else { gearName = p.product.isEmpty && p.category == "Magazines" ? "Magazines" : p.product }
                if let price = p.shelfPrice { cost.priceText = Formatters.plainNumber(price) }
                if let c = p.currency { cost.currency = c }
                if let r = p.exchangeRate, cost.currency != home { cost.rateText = Formatters.plainNumber(r) }
                if let t = p.taxPresetID { cost.taxPresetID = t }
                if let comps = p.taxComponents {
                    if comps.isEmpty {
                        cost.taxPresetID = nil
                    } else if let match = presets.first(where: { $0.components == comps }) {
                        cost.taxPresetID = match.id
                    } // Taxes that changed since: a new purchase uses the default tax.
                }
                if !p.bulletWeight.isEmpty { bulletWeight = p.bulletWeight }
                if let t = p.ammoType { ammoType = t }
                if let b = p.boxes { boxesText = "\(b)" }
                if let r = p.roundsPerBox { perBoxText = "\(r)" }
            }
            if caliberID == nil, kind == .ammo, calibers.count == 1 { caliberID = calibers.first?.id }
        }
        initialCost = cost
    }

    private func addPending(_ urls: [URL]) {
        for url in urls {
            do { pending.append(try Attachments.make(from: url, kind: .document)) } catch { saveError = error.localizedDescription }
        }
    }

    private func save() {
        ArmoryLog.library.notice("Saving \(kind.rawValue, privacy: .public) purchase \(editingID?.uuidString ?? "new", privacy: .public), \(pending.count, privacy: .public) receipts")
        let breakdown = (isEditing && cost == initialCost) ? nil : costResult.breakdown
        switch kind {
        case .ammo:
            guard let q = quantity, let c = selectedCaliber else { return }
            let lot = editingLot ?? AmmoLot()
            if let existing = editingLot {
                do {
                    try existing.setQuantityPurchased(q)
                    if leftText != initialLeftText, let left = roundsLeft {
                        try existing.adjustRemaining(to: left, reason: countReason.stored, in: context)
                    }
                } catch ModelError.invalidRemaining(let maxLeft) {
                    context.rollback()
                    saveError = "Rounds left must be between 0 and \(Formatters.rounds(maxLeft))."
                    return
                } catch ModelError.quantityBelowUsed(let used) {
                    context.rollback()
                    saveError = "\(Formatters.rounds(used)) rounds from this purchase are already used (range trips and corrections), so the quantity can't be lower than that."
                    return
                } catch { context.rollback(); saveError = error.localizedDescription; return }
            } else {
                lot.quantityPurchased = q
                lot.quantityRemaining = q
                context.insert(lot)
            }
            if lot.canChangeCaliber || lot.caliber == nil { lot.caliber = c }
            lot.product = product.trimmingCharacters(in: .whitespaces)
            lot.bulletWeight = bulletWeight
            lot.ammoType = ammoType
            lot.roundsPerBox = perBox ?? 0
            lot.purchaseDate = date
            lot.store = store
            lot.notes = notes
            if let breakdown { lot.cost = breakdown }
            if isEditing { lot.updateTripCosts() }
            for a in pending { context.insert(a); a.lot = lot }
            if !isEditing {
                if partlyUsed, let left = roundsLeft {
                    do { try lot.markUsedBeforeTracking(remaining: left, in: context) } catch {
                        context.rollback()
                        saveError = error.localizedDescription
                        return
                    }
                }
                state.selectedLotID = lot.id
            }
        case .gear:
            let g = editingGear ?? GearItem()
            if editingGear == nil { context.insert(g) }
            g.name = gearName.trimmingCharacters(in: .whitespaces)
            g.category = gearCategory
            g.firearm = firearms.first { $0.id == gearFirearmID }
            g.purchaseDate = date
            g.store = store
            g.notes = notes
            g.quantity = gearQuantity ?? 1
            g.capacity = isMagazine ? capacity : nil
            g.includedWithFirearm = includedWithFirearm
            if g.includedWithFirearm { g.cost = nil } else if let breakdown { g.cost = breakdown }
            for a in pending { context.insert(a); a.gear = g }
            if !isEditing { state.selectedGearID = g.id }
        case .firearm:
            return
        }
        if let wishID = prefill?.wishlistItemID, let item = wishlist.first(where: { $0.id == wishID }) {
            ArmoryLog.library.notice("Deleting wishlist item \(item.id, privacy: .public) (bought)")
            context.delete(item)
        }
        context.saveOrAlert()
        dismiss()
    }

    private func saveToWishlist() {
        let w = WishlistItem()
        w.kind = kind == .ammo ? .ammo : .gear
        w.name = kind == .ammo ? [selectedCaliber?.name, product.isEmpty ? nil : product].compactMap { $0 }.joined(separator: " · ") : gearName
        let qty = kind == .ammo ? (boxes ?? 1) : 1
        if let price = cost.shelfPrice(home: home, presets: presets) { w.price = WishlistMath.eachPrice(order: price, quantity: qty) }
        w.currency = cost.currency
        w.exchangeRate = cost.currency.uppercased() == home.uppercased() ? 1 : (MoneyParser.parse(cost.rateText, locale: .current) ?? 1)
        w.taxPresetID = cost.taxPresetID
        w.quantity = qty
        w.notes = notes
        context.insert(w)
        context.saveOrAlert()
        dismiss()
    }
}
