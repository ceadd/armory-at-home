import ArmoryKit
import SwiftUI

struct PurchaseSheet: View {
    let kind: PurchaseKind
    let prefill: PurchasePrefill?
    @Environment(\.dismiss) private var dismiss
    var body: some View { VStack { Text("Purchase"); Button("Close") { dismiss() } }.padding(40) }
}
