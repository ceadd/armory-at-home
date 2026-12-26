import AppKit
import ArmoryKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            TaxPresetsEditor().tabItem { Label("Taxes", systemImage: "percent") }
            BackupSettings().tabItem { Label("Backups", systemImage: "externaldrive") }
            UpdateSettings().tabItem { Label("Updates", systemImage: "arrow.down.circle") }
        }
        .frame(width: 600, height: 460)
    }
}

private struct GeneralSettings: View {
    @AppStorage(SettingsKeys.homeCurrency) private var home = SettingsDefaults.homeCurrency
    @AppStorage(SettingsKeys.defaultExchangeRate) private var rate = SettingsDefaults.exchangeRate
    @AppStorage(SettingsKeys.defaultTaxPresetID) private var presetID = ""
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @Query private var lots: [AmmoLot]
    @Query private var firearms: [Firearm]
    private var hasRecords: Bool { !lots.isEmpty || !firearms.isEmpty }

    private var currencies: [String] {
        Array(Set(["CAD", "USD", "EUR", "GBP", "AUD", "NZD", SettingsDefaults.homeCurrency, home])).sorted()
    }

    var body: some View {
        Form {
            Picker("Home currency", selection: $home) {
                ForEach(currencies, id: \.self) { Text($0).tag($0) }
            }
            Text("Totals are shown in this currency. Purchases made in US dollars are converted.").font(.caption).foregroundStyle(.secondary)
            if hasRecords {
                Text("Changing this doesn't convert purchases you've already logged; their amounts stay as recorded.").font(.caption).foregroundStyle(.orange)
            }
            if home != "USD" {
                TextField("US dollar exchange rate", text: $rate, prompt: Text("1.40"))
                if (MoneyParser.parse(rate, locale: .current) ?? 0) <= 0 {
                    Text("Enter a rate above 0, e.g. 1.40 means US$1 = \(home) 1.40.").font(.caption).foregroundStyle(.red)
                } else {
                    Text("US$1 = \(home) \(rate). You can change it on each purchase.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Picker("Default tax", selection: $presetID) {
                Text("No tax").tag("")
                ForEach(presets.filter { !$0.components.isEmpty }) { Text($0.name).tag($0.id.uuidString) }
            }
            Text("Used for new purchases. Pick your province so tax is added for you.").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

struct TaxPresetsEditor: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TaxPreset.sortOrder) private var presets: [TaxPreset]
    @State private var selection: UUID?
    /// Changes when Restore Defaults is pressed, so the open preset drops what was typed.
    @State private var defaultsRestored = 0

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(presets) { p in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).lineLimit(1)
                            Text(p.components.isEmpty ? "No tax" : p.components.map { "\($0.label) \(Formatters.percent($0.rate))" }.joined(separator: " + "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(p.id)
                    }
                }
                HStack {
                    Button { addCustom() } label: { Image(systemName: "plus") }.accessibilityLabel("Add tax preset")
                    Button {
                        if let p = presets.first(where: { $0.id == selection }), !p.isBuiltIn { ArmoryLog.library.notice("Deleting tax preset \(p.id, privacy: .public)"); context.delete(p); selection = nil; context.saveOrAlert() }
                    } label: { Image(systemName: "minus") }
                        .accessibilityLabel("Delete tax preset")
                        .disabled(presets.first { $0.id == selection }?.isBuiltIn ?? true)
                    Spacer()
                    Button("Restore Defaults") { restoreDefaults() }
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .frame(width: 250)
            Divider()
            Group {
                if let p = presets.first(where: { $0.id == selection }) {
                    PresetForm(preset: p, reload: defaultsRestored).id(p.id)
                } else {
                    Text("Select a tax preset to edit it.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func addCustom() {
        let p = TaxPreset()
        p.name = "Custom sales tax"
        p.components = [TaxComponent(label: "Sales tax", rate: Decimal(string: "0.05")!)]
        p.sortOrder = (presets.map(\.sortOrder).max() ?? 0) + 1
        context.insert(p)
        context.saveOrAlert()
        selection = p.id
    }

    private func restoreDefaults() {
        for (i, builtIn) in BuiltInTaxPresets.all.enumerated() {
            if let p = presets.first(where: { $0.isBuiltIn && $0.sortOrder == i }) {
                p.name = builtIn.name
                p.components = builtIn.components
            } else {
                let p = TaxPreset(); p.name = builtIn.name; p.components = builtIn.components; p.isBuiltIn = true; p.sortOrder = i
                context.insert(p)
            }
        }
        context.saveOrAlert()
        defaultsRestored += 1
    }
}

private struct PresetForm: View {
    @Bindable var preset: TaxPreset
    let reload: Int
    @Environment(\.modelContext) private var context

    struct Row: Identifiable {
        let id = UUID()
        var label: String
        var rate: String
        var isValid: Bool { (MoneyParser.parse(rate, locale: .current) ?? -1) >= 0 && !rate.isEmpty }
    }

    @State private var rows: [Row] = []
    /// What the boxes held when they were last filled in or saved. Only a difference from this is written back.
    @State private var saved: [[String]] = []
    private var typed: [[String]] { rows.map { [$0.label, $0.rate] } }

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if preset.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        Form {
            TextField("Name", text: $preset.name)
            Section {
                ForEach($rows) { $row in
                    HStack {
                        TextField("Label", text: $row.label).onSubmit(commit)
                        TextField("Rate %", text: $row.rate).frame(width: 70).onSubmit(commit)
                        Text("%")
                        Button {
                            rows.removeAll { $0.id == row.id }
                            commit()
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove this tax")
                    }
                    if !row.isValid {
                        Text("Enter a rate like 7 or 9.975.").font(.caption).foregroundStyle(.red)
                    }
                }
                Button("Add Tax") { rows.append(Row(label: "Tax", rate: "5")); commit() }
            } header: {
                Text("Taxes (applied to the price before tax)")
            } footer: {
                Text("Changes are saved when you press Return or close Settings.").foregroundStyle(.secondary)
            }
            if preset.isBuiltIn {
                Text("Built-in preset. Edit it if rates change; Restore Defaults puts it back.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: load)
        .onChange(of: reload, load)
        // Changed by something else while it's open: show the new rates instead of writing the old ones back.
        .onChange(of: preset.isGone ? [] : preset.components, load)
        .onDisappear(perform: commit)
    }

    private func load() {
        guard !preset.isGone else { return }
        rows = preset.components.map { Row(label: $0.label, rate: Formatters.plainNumber($0.rate * 100)) }
        saved = typed
    }

    /// Saves only what was typed, and only when every row is valid, so a half-typed rate never drops a tax.
    private func commit() {
        // The preset may have just been deleted (minus button).
        guard !preset.isGone else { return }
        guard typed != saved, rows.allSatisfy(\.isValid) else {
            if context.hasChanges { context.saveOrAlert() } // its name
            return
        }
        saved = typed
        preset.components = rows.map { r in
            TaxComponent(label: r.label.isEmpty ? "Tax" : r.label, rate: (MoneyParser.parse(r.rate, locale: .current) ?? 0) / 100)
        }
        context.saveOrAlert()
    }
}

private struct BackupSettings: View {
    @AppStorage(SettingsKeys.autoBackupEnabled) private var enabled = false
    @AppStorage(SettingsKeys.autoBackupFrequency) private var frequency = BackupFrequency.weekly.rawValue
    @AppStorage(SettingsKeys.autoBackupKeep) private var keep = 10
    @AppStorage(SettingsKeys.lastAutoBackup) private var lastBackup = 0.0
    @AppStorage(AutoBackupController.lastErrorKey) private var lastError = ""
    @Environment(\.modelContext) private var context
    @State private var folder: URL? = AutoBackupController.resolveFolder()
    @State private var backingUp = false

    var body: some View {
        Form {
            Section {
                Toggle("Back up automatically", isOn: Binding(get: { enabled }, set: { on in
                    if on && folder == nil { chooseFolder() }
                    enabled = on && folder != nil
                }))
                LabeledContent("Folder") {
                    HStack {
                        Text(folder?.path(percentEncoded: false) ?? "Not chosen").lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                        Button("Choose…") { chooseFolder() }
                    }
                }
                Picker("How often", selection: $frequency) {
                    ForEach(BackupFrequency.allCases) { Text($0.displayName).tag($0.rawValue) }
                }
                Stepper("Keep the last \(keep) backups", value: $keep, in: 1...100)
            } footer: {
                Text("Backups run while Armory At Home is open. Pick a folder on an external drive or a synced folder to keep a copy off this Mac.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Last automatic backup", value: lastBackup > 0 ? Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened) : "Never")
                if !lastError.isEmpty {
                    Label(lastError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                HStack {
                    Button(backingUp ? "Backing Up…" : "Back Up Now") {
                        backingUp = true
                        Task {
                            lastError = await AutoBackupController(container: context.container).runNow() ?? ""
                            backingUp = false
                        }
                    }
                    .disabled(folder == nil || backingUp)
                    Button("Show in Finder") { if let folder { NSWorkspace.shared.open(folder) } }.disabled(folder == nil)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use This Folder"
        panel.message = "Choose where automatic backups are saved."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try AutoBackupController.saveFolder(url)
            folder = url
            lastError = ""
        } catch {
            lastError = "That folder can't be used: \(error.localizedDescription)"
        }
    }
}

private struct UpdateSettings: View {
    @AppStorage(SettingsKeys.autoCheckUpdates) private var autoCheck = true
    @AppStorage(SettingsKeys.lastUpdateCheck) private var lastCheck = 0.0
    @Environment(UpdateController.self) private var updates

    var body: some View {
        Form {
            Toggle("Check for updates automatically", isOn: $autoCheck)
            Text("Once a day, Armory At Home asks GitHub whether a newer version exists. Nothing about you or your library is sent.")
                .font(.caption).foregroundStyle(.secondary)
            LabeledContent("Version", value: AppInfo.version)
            LabeledContent("Last checked", value: lastCheck > 0 ? Date(timeIntervalSince1970: lastCheck).formatted(date: .abbreviated, time: .shortened) : "Never")
            Button("Check Now") { Task { await updates.check(userInitiated: true) } }
        }
        .formStyle(.grouped)
    }
}
