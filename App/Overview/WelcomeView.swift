import SwiftUI

/// Shown on the Overview while the library is empty.
struct WelcomeView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 52))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Welcome to Armory At Home")
                    .font(.largeTitle.weight(.semibold))
                Text("Start by adding what you own. Totals, cost per round and stock levels keep themselves up to date.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            HStack(spacing: 14) {
                welcomeButton("Add a Firearm", systemImage: "scope") { state.sheet = .editFirearm(nil) }
                welcomeButton("Log Ammo", systemImage: "shippingbox") { state.sheet = .purchase(.ammo, nil) }
                welcomeButton("Set Up Calibers", systemImage: "circle.grid.2x1") { state.sheet = .caliberEditor(nil) }
            }
            Label("Your data stays on this Mac. Use File › Back Up… to keep a copy somewhere safe.", systemImage: "lock")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func welcomeButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: systemImage).font(.system(size: 26))
                Text(title).font(.headline)
            }
            .frame(width: 170, height: 110)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}
