import ArmoryKit
import SwiftData
import SwiftUI

enum FirearmFilter: String, CaseIterable, Identifiable {
    case all = "All", restricted = "Restricted", missingReceipt = "Missing receipt", staleValue = "Value is stale", sold = "Sold"
    var id: String { rawValue }

    func matches(_ g: Firearm, now: Date) -> Bool {
        switch self {
        case .all: g.status == .owned
        case .restricted: g.status == .owned && (g.classification == .restricted || g.classification == .prohibited)
        case .missingReceipt: g.status == .owned && g.documents.isEmpty
        case .staleValue:
            g.status == .owned && (g.estimatedValue == nil || (g.valueUpdatedAt.map { now.timeIntervalSince($0) > 365 * 86400 } ?? true))
        case .sold: g.status == .sold
        }
    }
}

enum FirearmSort: String, CaseIterable, Identifiable {
    case name = "Name", value = "Value", acquired = "Date acquired"
    var id: String { rawValue }
}

struct FirearmListView: View {
    @Binding var selection: UUID?
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var firearms: [Firearm]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var filter: FirearmFilter = .all
    @State private var sort: FirearmSort = .name
    @State private var pendingDelete: Firearm?

    private var visible: [Firearm] {
        let now = Date.now
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return firearms
            .filter { filter.matches($0, now: now) }
            .filter { g in
                q.isEmpty || [g.make, g.model, g.nickname, g.serialNumber, g.notes, g.sortedCalibers.map(\.name).joined(separator: " ")]
                    .contains { $0.lowercased().contains(q) }
            }
            .sorted { a, b in
                switch sort {
                case .name: a.displayName.localizedStandardCompare(b.displayName) == .orderedAscending
                case .value: (a.estimatedValue ?? a.paidTotal) > (b.estimatedValue ?? b.paidTotal)
                case .acquired: (a.acquiredDate ?? a.createdAt) > (b.acquiredDate ?? b.createdAt)
                }
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Picker("Show", selection: $filter) {
                    ForEach(FirearmFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                Menu {
                    Picker("Sort by", selection: $sort) {
                        ForEach(FirearmSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Sort firearms")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()
            List(selection: $selection) {
                ForEach(visible) { g in
                    row(g).tag(g.id)
                        .contextMenu {
                            Button("Edit…") { state.sheet = .editFirearm(g.id) }
                            Divider()
                            Button("Delete…", role: .destructive) { pendingDelete = g }
                        }
                }
            }
            .listStyle(.inset)
            .overlay {
                if visible.isEmpty && !firearms.isEmpty {
                    Text(state.searchText.isEmpty ? "Nothing matches this filter." : "No results for “\(state.searchText)”.")
                        .foregroundStyle(.secondary)
                }
            }
            .onDeleteCommand {
                if let id = selection, let g = firearms.first(where: { $0.id == id }) { pendingDelete = g }
            }
        }
        .onAppear {
            if selection == nil { selection = visible.first?.id }
        }
        .confirmDelete(firearm: $pendingDelete) { g in
            if selection == g.id { selection = nil }
            ArmoryLog.library.notice("Deleting firearm \(g.id, privacy: .public)")
            context.delete(g)
            context.saveOrAlert()
        }
    }

    private func row(_ g: Firearm) -> some View {
        HStack(spacing: 12) {
            AttachmentImage(data: g.photos.first?.thumbnail)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(g.displayName).fontWeight(.semibold).lineLimit(1)
                Text(([g.sortedCalibers.map(\.name).joined(separator: ", "), g.action.displayName].filter { !$0.isEmpty }).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(Formatters.moneyShort(g.estimatedValue ?? g.paidTotal, currency: currency))
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    func confirmDelete(firearm: Binding<Firearm?>, perform: @escaping (Firearm) -> Void) -> some View {
        confirmationDialog("Delete \(firearm.wrappedValue?.displayName ?? "firearm")?",
                           isPresented: Binding(get: { firearm.wrappedValue != nil }, set: { if !$0 { firearm.wrappedValue = nil } }),
                           presenting: firearm.wrappedValue) { g in
            Button("Delete", role: .destructive) { perform(g); firearm.wrappedValue = nil }
            Button("Cancel", role: .cancel) { firearm.wrappedValue = nil }
        } message: { _ in
            Text("Its photos and documents are deleted too. Range trips keep their round counts. Tip: mark it as sold instead to keep its history.")
        }
    }
}
