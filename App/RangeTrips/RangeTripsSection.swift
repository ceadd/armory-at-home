import AppKit
import ArmoryKit
import SwiftData
import SwiftUI

struct RangeTripsSection: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \RangeTrip.date, order: .reverse) private var trips: [RangeTrip]
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency
    @State private var pendingDelete: RangeTrip?

    private var visible: [RangeTrip] {
        let q = state.searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return trips }
        return trips.filter { t in
            t.location.lowercased().contains(q) || t.notes.lowercased().contains(q) ||
                (t.entries ?? []).contains { ($0.firearm?.displayName ?? "").lowercased().contains(q) || ($0.caliber?.name ?? "").lowercased().contains(q) }
        }
    }

    var body: some View {
        @Bindable var state = state
        ResizableColumns(key: "rangeTrips", ideal: 310, min: 260, max: 440, otherMin: 420) {
            List(selection: $state.selectedTripID) {
                ForEach(visible) { trip in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trip.date.formatted(date: .abbreviated, time: .omitted)).fontWeight(.medium)
                            Text(trip.location.isEmpty ? "No location" : trip.location).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(Formatters.rounds(trip.totalRounds)) rds").monospacedDigit()
                            Text(Formatters.money(trip.ammoCost, currency: currency)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .tag(trip.id)
                    .contextMenu {
                        Button("Edit…") { state.sheet = .rangeTrip(trip.id) }
                        Button("Delete…", role: .destructive) { pendingDelete = trip }
                    }
                }
            }
            .listStyle(.inset)
            .onDeleteCommand {
                if let id = state.selectedTripID, let t = trips.first(where: { $0.id == id }) { pendingDelete = t }
            }
        } trailing: {
            Group {
                if let id = state.selectedTripID, let trip = trips.first(where: { $0.id == id }) {
                    RangeTripDetail(trip: trip) { pendingDelete = trip }
                } else if trips.isEmpty {
                    EmptyStateView(title: "No range trips yet", systemImage: "target",
                                   message: "Log a trip and the rounds you shot come out of stock automatically.",
                                   actionTitle: "Log Range Trip") { state.sheet = .rangeTrip(nil) }
                } else {
                    EmptyStateView(title: "Select a trip", systemImage: "target", message: "Pick a trip to see what you shot.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Range Trips")
        .onAppear { if state.selectedTripID == nil { state.selectedTripID = trips.first?.id } }
        .confirmationDialog("Delete this range trip?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { trip in
            Button("Delete", role: .destructive) {
                if state.selectedTripID == trip.id { state.selectedTripID = nil }
                pendingDelete = nil
                do {
                    ArmoryLog.library.notice("Deleting range trip \(trip.id, privacy: .public)")
                    try RangeTripEditor.delete(trip, in: context)
                    ArmoryLog.library.notice("Deleting range trip: done")
                } catch {
                    ArmoryLog.library.error("Deleting range trip: failed (\(ArmoryLog.code(error), privacy: .public))")
                    context.rollback()
                    let alert = NSAlert()
                    alert.messageText = "Couldn't delete the range trip"
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        } message: { trip in
            Text("\(Formatters.rounds(trip.totalRounds)) rounds will go back into stock.")
        }
    }
}

struct RangeTripDetail: View {
    let trip: RangeTrip
    var onDelete: () -> Void
    @Environment(AppState.self) private var state
    @AppStorage(SettingsKeys.homeCurrency) private var currency = SettingsDefaults.homeCurrency

    var body: some View {
        // Reading a record that was deleted or restored over stops the app.
        if trip.isGone { Color.clear } else { content }
    }

    @ViewBuilder private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(trip.date.formatted(date: .complete, time: .omitted)).font(.title2.weight(.semibold))
                    Text(trip.location.isEmpty ? "No location" : trip.location).foregroundStyle(.secondary)
                }
                HStack(spacing: 14) {
                    StatCard(title: "Rounds fired", value: Formatters.rounds(trip.totalRounds)) { Text("\((trip.entries ?? []).count) firearm\((trip.entries ?? []).count == 1 ? "" : "s")") }
                    StatCard(title: "Ammo cost", value: Formatters.money(trip.ammoCost, currency: currency)) { Text("at what you paid") }
                }
                Card(title: "What you shot") {
                    ForEach((trip.entries ?? []).sorted { $0.createdAt < $1.createdAt }) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if let g = e.firearm {
                                    Button(g.displayName) { state.show(firearm: g.id) }.buttonStyle(.link)
                                } else {
                                    Text("No firearm")
                                }
                                Text(e.caliber?.name ?? "").foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Formatters.rounds(e.rounds)) rds · \(Formatters.money(e.ammoCost, currency: currency))").monospacedDigit()
                            }
                            ForEach(e.draws ?? []) { d in
                                Text("\(Formatters.rounds(d.rounds)) from \(d.lot?.product ?? "a deleted purchase") at \(Formatters.perRound(d.costPerRoundAtTime, currency: currency))/rd")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                    }
                }
                if !trip.notes.isEmpty {
                    Card(title: "Notes") { Text(trip.notes) }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Delete Trip…", role: .destructive, action: onDelete)
                Spacer()
                Button("Edit…") { state.sheet = .rangeTrip(trip.id) }
            }
            .padding(12)
            .background(.bar)
        }
    }
}
