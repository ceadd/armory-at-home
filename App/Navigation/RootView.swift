import AppKit
import ArmoryKit
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state
    @Environment(UpdateController.self) private var updates
    @FocusState private var searchFocused: Bool
    @Query private var firearms: [Firearm]
    @Query private var lots: [AmmoLot]
    @Query private var calibers: [Caliber]
    @Query private var presets: [TaxPreset]
    @Query private var gear: [GearItem]
    @State private var routed = false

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
        .onAppear(perform: applyScreenshotRoute)
        #if DEBUG
        .onAppear { DebugHooks.applyWindowWidth() }
        #endif
        .alert("An older version of Armory At Home changed your library", isPresented: $state.offerNewerLegacyLibrary) {
            Button("Use the Newer Copy") { LibraryLocation.switchToLegacyAndRelaunch() }
            Button("Keep This Library", role: .cancel) { LibraryLocation.rememberLegacyState() }
        } message: {
            Text("Your library was moved when you updated, but an older copy of the app has been used since, so its changes (like new photos) aren't showing here.\n\nUse that newer copy? Your current library is kept in a \"Set aside\" folder, not deleted. Armory At Home will restart.")
        }
        .sheet(item: Binding(get: { updates.available }, set: { updates.available = $0 })) { info in
            UpdateSheet(info: info)
        }
    }

    @ViewBuilder private var detail: some View {
        switch state.selection ?? .overview {
        case .overview: OverviewView()
        case .firearms: FirearmsSection()
        case .ammunition: AmmoSection()
        case .gear: GearSection()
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
                Button("Magazines…") { state.sheet = .purchase(.gear, PurchasePrefill(category: "Magazines")) }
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
        case let .firearmFromWishlist(id): FirearmEditorSheet(firearmID: nil, wishlistItemID: id)
        case let .purchase(kind, prefill):
            if kind == .firearm { FirearmEditorSheet(firearmID: nil) } else { PurchaseSheet(kind: kind, prefill: prefill) }
        case let .editPurchase(kind, id): PurchaseSheet(kind: kind, editingID: id)
        case let .rangeTrip(id): RangeTripSheet(tripID: id)
        case let .rangeTripPrefilled(rows): RangeTripSheet(tripID: nil, prefillLines: rows.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
        case let .wishlistItem(id): WishlistItemSheet(itemID: id)
        case let .caliberEditor(id): CaliberEditorSheet(caliberID: id)
        case let .adjustCount(id): AdjustCountSheet(lotID: id)
        }
    }

    /// `-screenshotRoute` opens a specific screen with demo data (README screenshots).
    private func applyScreenshotRoute() {
        guard !routed, let route = LaunchOptions.current.screenshotRoute else { return }
        routed = true
        DispatchQueue.main.async {
            if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) ?? NSApp.mainWindow {
                window.setContentSize(NSSize(width: 1440, height: 900))
                window.center()
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            }
        }
        switch route {
        case .overview:
            state.selection = .overview
        case .firearm:
            state.selection = .firearms
            state.selectedFirearmID = firearms.first { $0.model.hasPrefix("T3x") }?.id
        case .ammo:
            state.selection = .ammunition
            state.selectedLotID = lots.first { $0.product.hasPrefix("Hornady") }?.id
        case .purchases:
            state.selection = .purchases
        case .gear:
            state.selection = .gear
            state.selectedGearID = gear.first { $0.name.hasPrefix("Leupold") }?.id
        case .purchaseSheet:
            state.selection = .overview
            var p = PurchasePrefill(caliberID: calibers.first { $0.name == "9mm" }?.id, product: "Federal American Eagle 115 gr FMJ")
            p.shelfPrice = Decimal(string: "79.96")
            p.currency = "CAD"
            p.taxPresetID = presets.first { $0.name.hasPrefix("British Columbia") }?.id
            p.boxes = 4
            p.roundsPerBox = 50
            p.bulletWeight = "115 gr"
            state.sheet = .purchase(.ammo, p)
        case .rangeTripSheet:
            state.selection = .rangeTrips
            state.sheet = .rangeTripPrefilled(["Beretta": 150, "Ruger 10/22": 200])
        }
    }
}
