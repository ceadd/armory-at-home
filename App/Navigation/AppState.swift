import ArmoryKit
import AppKit
import Foundation
import Observation

/// What a purchase sheet starts with (Buy Again, Mark as Bought, screenshots).
struct PurchasePrefill {
    var caliberID: UUID?
    var firearmID: UUID? = nil
    var category: String? = nil
    var product = ""
    var shelfPrice: Decimal?
    var currency: String?
    var exchangeRate: Decimal?
    var taxPresetID: UUID?
    /// Taxes from an earlier purchase; matched to a preset when the sheet opens.
    var taxComponents: [TaxComponent]?
    var bulletWeight = ""
    var ammoType: AmmoType?
    var boxes: Int?
    var roundsPerBox: Int?
    /// When set, this wishlist item is removed once the purchase is saved.
    var wishlistItemID: UUID?
}

enum ActiveSheet: Identifiable {
    case editFirearm(UUID?)
    /// New firearm from a wishlist item; the item is removed only when the firearm is saved.
    case firearmFromWishlist(UUID)
    case purchase(PurchaseKind, PurchasePrefill?)
    case editPurchase(PurchaseKind, UUID)
    case rangeTrip(UUID?)
    /// Screenshot route only: a new trip with rows already filled in.
    case rangeTripPrefilled([String: Int])
    case wishlistItem(UUID?)
    case caliberEditor(UUID?)
    case adjustCount(UUID)

    var id: String {
        switch self {
        case let .editFirearm(id): "firearm-\(id?.uuidString ?? "new")"
        case let .firearmFromWishlist(id): "firearm-wish-\(id.uuidString)"
        case let .purchase(kind, _): "purchase-\(kind.rawValue)"
        case let .editPurchase(kind, id): "edit-\(kind.rawValue)-\(id.uuidString)"
        case let .rangeTrip(id): "trip-\(id?.uuidString ?? "new")"
        case .rangeTripPrefilled: "trip-prefilled"
        case let .wishlistItem(id): "wish-\(id?.uuidString ?? "new")"
        case let .caliberEditor(id): "caliber-\(id?.uuidString ?? "new")"
        case let .adjustCount(id): "adjust-\(id.uuidString)"
        }
    }
}

@MainActor @Observable final class AppState {
    var selection: SidebarItem? = .overview
    var searchText = ""
    var sheet: ActiveSheet?
    var selectedFirearmID: UUID?
    var selectedLotID: UUID?
    var selectedTripID: UUID?
    var selectedGearID: UUID?
    var focusSearchToken = 0
    /// The library is being replaced: windows show `RestoringView` instead of records, and nothing may change the library.
    var isRestoring = false
    /// An older version changed the old library after it was moved; offer to use it.
    var offerNewerLegacyLibrary = false

    /// A form, confirmation, message or file panel is open on any window. Covers the ones each screen opens by itself too.
    var isFormOpen: Bool { sheet != nil || NSApp.windows.contains { $0.attachedSheet != nil } }

    /// ⌘N: add whatever fits the section being looked at.
    func addForCurrentSection() {
        switch selection {
        case .firearms, .overview, nil: sheet = .editFirearm(nil)
        case .ammunition, .purchases: sheet = .purchase(.ammo, nil)
        case .gear: sheet = .purchase(.gear, nil)
        case let .caliber(id): sheet = .purchase(.ammo, PurchasePrefill(caliberID: id))
        case .rangeTrips: sheet = .rangeTrip(nil)
        case .wishlist: sheet = .wishlistItem(nil)
        }
    }

    func show(firearm id: UUID) {
        selection = .firearms
        selectedFirearmID = id
    }

    func show(gear id: UUID) {
        selection = .gear
        selectedGearID = id
    }

    func show(lot id: UUID) {
        selection = .ammunition
        selectedLotID = id
    }
}
