import SwiftUI

struct FirearmEditorSheet: View {
    let firearmID: UUID?
    @Environment(\.dismiss) private var dismiss
    var body: some View { VStack { Text("Firearm editor"); Button("Close") { dismiss() } }.padding(40) }
}
