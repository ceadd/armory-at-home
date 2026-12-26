import ArmoryKit
import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var allCalibers: [Caliber]
    @Query private var firearms: [Firearm]
    @Query private var wishlist: [WishlistItem]
    @Query private var gear: [GearItem]
    @State private var caliberToDelete: Caliber?
    private var calibers: [Caliber] { allCalibers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    @State private var blockedMessage: String?

    var body: some View {
        @Bindable var state = state
        List(selection: $state.selection) {
            Section("Library") {
                ForEach(SidebarItem.library, id: \.self) { item in
                    Label(item.title, systemImage: item.systemImage)
                        .badge(badge(for: item))
                        .tag(item)
                }
            }
            Section {
                ForEach(calibers) { caliber in
                    caliberRow(caliber)
                        .tag(SidebarItem.caliber(caliber.id))
                        .contextMenu {
                            Button("Edit Caliber…") { state.sheet = .caliberEditor(caliber.id) }
                            Button("Log Purchase…") { state.sheet = .purchase(.ammo, PurchasePrefill(caliberID: caliber.id)) }
                            Divider()
                            Button("Delete Caliber…", role: .destructive) { requestDelete(caliber) }
                        }
                }
            } header: {
                HStack {
                    Text("Calibers")
                    Spacer()
                    Button {
                        state.sheet = .caliberEditor(nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("Add a caliber")
                    .accessibilityLabel("Add caliber")
                }
            }
        }
        .listStyle(.sidebar)
        .confirmationDialog("Delete \(caliberToDelete?.name ?? "caliber")?", isPresented: Binding(get: { caliberToDelete != nil }, set: { if !$0 { caliberToDelete = nil } }), presenting: caliberToDelete) { caliber in
            Button("Delete", role: .destructive) {
                if state.selection == .caliber(caliber.id) { state.selection = .ammunition }
                ArmoryLog.library.notice("Deleting caliber \(caliber.id, privacy: .public)")
                context.delete(caliber)
                context.saveOrAlert()
                caliberToDelete = nil
            }
            Button("Cancel", role: .cancel) { caliberToDelete = nil }
        }
        .alert("Can't delete this caliber", isPresented: Binding(get: { blockedMessage != nil }, set: { if !$0 { blockedMessage = nil } })) {
            Button("OK") { blockedMessage = nil }
        } message: {
            Text(blockedMessage ?? "")
        }
    }

    private func caliberRow(_ caliber: Caliber) -> some View {
        let rounds = caliber.roundsOnHand
        let low = caliber.targetRounds > 0 && rounds < caliber.targetRounds
        return HStack(spacing: 8) {
            Circle().fill(CaliberPalette.color(caliber.colorIndex)).frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(caliber.name)
            Spacer()
            Text(Formatters.rounds(rounds))
                .monospacedDigit()
                .foregroundStyle(low ? Color.orange : Color.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(low ? "\(rounds) rounds, below target" : "\(rounds) rounds")
    }

    private func badge(for item: SidebarItem) -> Text? {
        switch item {
        case .firearms:
            let n = firearms.filter { $0.status == .owned }.count
            return n > 0 ? Text("\(n)") : nil
        case .ammunition:
            let n = calibers.reduce(0) { $0 + $1.roundsOnHand }
            return n > 0 ? Text(Formatters.rounds(n)) : nil
        case .wishlist:
            return wishlist.isEmpty ? nil : Text("\(wishlist.count)")
        case .gear:
            return gear.isEmpty ? nil : Text("\(gear.count)")
        default:
            return nil
        }
    }

    private func requestDelete(_ caliber: Caliber) {
        let lots = caliber.lots?.count ?? 0
        let guns = caliber.firearms?.count ?? 0
        let trips = Set((caliber.tripEntries ?? []).compactMap { $0.trip?.id }).count
        if caliber.isInUse {
            var parts: [String] = []
            if guns > 0 { parts.append("\(guns) firearm\(guns == 1 ? "" : "s")") }
            if lots > 0 { parts.append("\(lots) ammo purchase\(lots == 1 ? "" : "s")") }
            if trips > 0 { parts.append("\(trips) range trip\(trips == 1 ? "" : "s")") }
            blockedMessage = "\(caliber.name) is still used by \(parts.joined(separator: ", ")). It can't be deleted while your records refer to it."
        } else {
            caliberToDelete = caliber
        }
    }
}
