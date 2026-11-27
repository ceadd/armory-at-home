import SwiftUI

struct WishlistItemSheet: View {
    let itemID: UUID?
    @Environment(\.dismiss) private var dismiss
    var body: some View { VStack { Text("Wishlist item"); Button("Close") { dismiss() } }.padding(40) }
}
