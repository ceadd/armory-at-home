import ArmoryKit
import SwiftData
import SwiftUI

struct FirearmsSection: View {
    @Environment(AppState.self) private var state
    @Query private var firearms: [Firearm]

    var body: some View {
        @Bindable var state = state
        ResizableColumns(key: "firearms", ideal: 320, min: 260, max: 460, otherMin: 420) {
            FirearmListView(selection: $state.selectedFirearmID)
        } trailing: {
            Group {
                if let id = state.selectedFirearmID, let firearm = firearms.first(where: { $0.id == id }) {
                    FirearmDetailView(firearm: firearm)
                        .id(firearm.id)
                } else if firearms.isEmpty {
                    EmptyStateView(title: "No firearms yet", systemImage: "scope",
                                   message: "Add your first firearm to keep its serial number, cost and photos in one place.",
                                   actionTitle: "Add a Firearm") { state.sheet = .editFirearm(nil) }
                } else {
                    EmptyStateView(title: "Select a firearm", systemImage: "scope", message: "Pick one from the list to see its details.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Firearms")
    }
}
