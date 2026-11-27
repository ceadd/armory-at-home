import AppKit
import ArmoryKit
import SwiftUI

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Armory At Home")
                .font(.title2.weight(.semibold))
            Text(version)
                .foregroundStyle(.secondary)
            Text("Keep records of your firearms and ammunition,\nand what they cost.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .font(.callout)
            Divider().padding(.horizontal, 40)
            Text("Made by CEADD")
                .font(.headline)
            Link("View on GitHub", destination: UpdateChecker.repositoryURL)
                .font(.callout)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
        .frame(width: 360)
    }
}
