import ArmoryKit
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state
    @FocusState private var searchFocused: Bool

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            detail
                .toolbar { toolbarContent }
        }
        .searchable(text: $state.searchText, placement: .toolbar, prompt: "Search guns, ammo, serials")
        .searchFocused($searchFocused)
        .onChange(of: state.focusSearchToken) { searchFocused = true }
        .onChange(of: state.selection) { state.searchText = "" }
        .sheet(item: $state.sheet) { sheet in
            sheetView(sheet)
        }
    }

    @ViewBuilder private var detail: some View {
        switch state.selection ?? .overview {
        case .overview: OverviewView()
        case .firearms: FirearmsSection()
        case .ammunition: AmmoSection()
        case .purchases: PurchasesListView()
        case .rangeTrips: RangeTripsSection()
        case .wishlist: WishlistView()
        case let .caliber(id): CaliberDetailView(caliberID: id)
        }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                state.sheet = .rangeTrip(nil)
            } label: {
                Label("Log Range Trip", systemImage: "target")
            }
            .help("Log a range trip (⇧⌘R)")
            Menu {
                Button("Firearm…") { state.sheet = .editFirearm(nil) }
                Button("Ammo Purchase…") { state.sheet = .purchase(.ammo, nil) }
                Button("Gear Purchase…") { state.sheet = .purchase(.gear, nil) }
                Divider()
                Button("Range Trip…") { state.sheet = .rangeTrip(nil) }
                Button("Wishlist Item…") { state.sheet = .wishlistItem(nil) }
            } label: {
                Label("Add", systemImage: "plus")
            }
            .help("Add something to your library")
        }
    }

    @ViewBuilder private func sheetView(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case let .editFirearm(id): FirearmEditorSheet(firearmID: id)
        case let .purchase(kind, prefill):
            if kind == .firearm { FirearmEditorSheet(firearmID: nil) } else { PurchaseSheet(kind: kind, prefill: prefill) }
        case let .editPurchase(kind, id): PurchaseSheet(kind: kind, editingID: id)
        case let .rangeTrip(id): RangeTripSheet(tripID: id)
        case let .wishlistItem(id): WishlistItemSheet(itemID: id)
        case let .caliberEditor(id): CaliberEditorSheet(caliberID: id)
        case let .adjustCount(id): AdjustCountSheet(lotID: id)
        }
    }
}
