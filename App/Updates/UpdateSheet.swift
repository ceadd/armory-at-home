import AppKit
import ArmoryKit
import SwiftUI

struct UpdateSheet: View {
    let info: UpdateInfo
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var working = false
    @State private var status = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Armory At Home \(info.version) is available").font(.title3.weight(.semibold))
                    Text("You have \(AppInfo.version). Your library is kept when you update.").foregroundStyle(.secondary)
                }
            }
            ScrollView {
                Text(notes).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(height: 160)
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            if working {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(status).foregroundStyle(.secondary) }
            } else if let error {
                Text(error).foregroundStyle(.red)
            }
            HStack {
                Link("View on GitHub", destination: info.pageURL)
                Spacer()
                Button("Later") { dismiss() }.keyboardShortcut(.cancelAction).disabled(working)
                Button("Install and Relaunch") {
                    working = true
                    error = nil
                    Task {
                        do {
                            try await AppUpdater.prepare(info) { status = $0 }
                            dismiss()
                            try? await Task.sleep(for: .milliseconds(400))
                            AppUpdater.quitForUpdate(container: context.container)
                        } catch {
                            ArmoryLog.updates.error("Update: failed (\(ArmoryLog.code(error), privacy: .public))")
                            self.error = error.localizedDescription
                            working = false
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(working || info.downloadURL == nil)
            }
        }
        .padding(20)
        .frame(width: 500)
    }

    private var notes: AttributedString {
        let text = info.notes.isEmpty ? "No release notes." : info.notes
        return (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}
