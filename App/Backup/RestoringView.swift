import SwiftUI

/// Takes the place of everything in a window while a restore replaces the library,
/// so nothing on screen can be holding a record that's about to go.
struct RestoringView: View {
    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Restoring your library…").font(.title3.weight(.semibold))
            Text("Your current data is being saved first. This can take a moment if you have many photos.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
