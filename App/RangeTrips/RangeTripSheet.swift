import SwiftUI

struct RangeTripSheet: View {
    let tripID: UUID?
    @Environment(\.dismiss) private var dismiss
    var body: some View { VStack { Text("Range trip"); Button("Close") { dismiss() } }.padding(40) }
}
