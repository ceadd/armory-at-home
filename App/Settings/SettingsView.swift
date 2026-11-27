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

    private var currencies: [String] {
        Array(Set(["CAD", "USD", "EUR", "GBP", "AUD", "NZD", SettingsDefaults.homeCurrency, home])).sorted()
    }

    var body: some View {
        Form {
            Picker("Home currency", selection: $home) {
                ForEach(currencies, id: \.self) { Text($0).tag($0) }
            }
            Text("Totals are shown in this currency. Purchases made in US dollars are converted.").font(.caption).foregroundStyle(.secondary)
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

    var body: some View {
        HSplitView {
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
                        if let p = presets.first(where: { $0.id == selection }), !p.isBuiltIn { context.delete(p); selection = nil; try? context.save() }
                    } label: { Image(systemName: "minus") }
                        .accessibilityLabel("Delete tax preset")
                        .disabled(presets.first { $0.id == selection }?.isBuiltIn ?? true)
                    Spacer()
                    Button("Restore Defaults") { restoreDefaults() }
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .frame(minWidth: 230, idealWidth: 250)
            Group {
                if let p = presets.first(where: { $0.id == selection }) {
                    PresetForm(preset: p).id(p.id)
                } else {
                    Text("Select a tax preset to edit it.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 300)
        }
    }

    private func addCustom() {
        let p = TaxPreset()
        p.name = "Custom sales tax"
        p.components = [TaxComponent(label: "Sales tax", rate: Decimal(string: "0.05")!)]
        p.sortOrder = (presets.map(\.sortOrder).max() ?? 0) + 1
        context.insert(p)
        try? context.save()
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
        try? context.save()
    }
}

private struct PresetForm: View {
    @Bindable var preset: TaxPreset
    @Environment(\.modelContext) private var context
    @State private var rows: [(label: String, rate: String)] = []

    var body: some View {
        Form {
            TextField("Name", text: $preset.name)
            Section("Taxes (applied to the price before tax)") {
                ForEach(rows.indices, id: \.self) { i in
                    HStack {
                        TextField("Label", text: Binding(get: { rows[i].label }, set: { rows[i].label = $0; commit() }))
                        TextField("Rate %", text: Binding(get: { rows[i].rate }, set: { rows[i].rate = $0; commit() }))
                            .frame(width: 70)
                        Text("%")
                        Button { rows.remove(at: i); commit() } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove this tax")
                    }
                }
                Button("Add Tax") { rows.append((label: "Tax", rate: "5")); commit() }
            }
            if preset.isBuiltIn {
                Text("Built-in preset. Edit it if rates change; Restore Defaults puts it back.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            rows = preset.components.map { (label: $0.label, rate: Formatters.plainNumber($0.rate * 100)) }
        }
    }

    private func commit() {
        let comps = rows.compactMap { r -> TaxComponent? in
            guard let pct = MoneyParser.parse(r.rate, locale: .current) else { return nil }
            return TaxComponent(label: r.label.isEmpty ? "Tax" : r.label, rate: pct / 100)
        }
        preset.components = comps
        try? context.save()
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
                    Button("Back Up Now") {
                        lastError = AutoBackupController(container: context.container).runNow() ?? ""
                    }
                    .disabled(folder == nil)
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
