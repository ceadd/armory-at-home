import SwiftUI

struct AdjustCountSheet: View {
    let lotID: UUID
    @Environment(\.dismiss) private var dismiss
    var body: some View { VStack { Text("Adjust count"); Button("Close") { dismiss() } }.padding(40) }
}
