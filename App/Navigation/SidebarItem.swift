import Foundation

enum SidebarItem: Hashable {
    case overview, firearms, ammunition, purchases, rangeTrips, wishlist
    case caliber(UUID)

    static let library: [SidebarItem] = [.overview, .firearms, .ammunition, .purchases, .rangeTrips, .wishlist]

    var title: String {
        switch self {
        case .overview: "Overview"
        case .firearms: "Firearms"
        case .ammunition: "Ammunition"
        case .purchases: "Purchases"
        case .rangeTrips: "Range Trips"
        case .wishlist: "Wishlist"
        case .caliber: "Caliber"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .firearms: "scope"
        case .ammunition: "shippingbox"
        case .purchases: "cart"
        case .rangeTrips: "calendar"
        case .wishlist: "heart"
        case .caliber: "circle.fill"
        }
    }
}
