import AppKit
import SwiftUI

struct UpdateSheet: View {
    let info: UpdateInfo
    @Environment(\.dismiss) private var dismiss
    @State private var downloading = false
    @State private var downloaded: URL?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Armory At Home \(info.version) is available").font(.title3.weight(.semibold))
                    Text("You have \(AppInfo.version).").foregroundStyle(.secondary)
                }
            }
            ScrollView {
                Text(notes).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(height: 160)
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            if let downloaded {
                Label("Downloaded to \(downloaded.deletingLastPathComponent().lastPathComponent). Drag Armory At Home into Applications to replace the old version, then reopen it. Your library is kept.", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            } else if let error {
                Text(error).foregroundStyle(.red)
            }
            HStack {
                Link("View on GitHub", destination: info.pageURL)
                Spacer()
                Button("Later") { dismiss() }.keyboardShortcut(.cancelAction)
                if downloaded == nil {
                    Button {
                        Task { await download() }
                    } label: {
                        if downloading { ProgressView().controlSize(.small) } else { Text("Download") }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(downloading)
                } else {
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private var notes: AttributedString {
        let text = info.notes.isEmpty ? "No release notes." : info.notes
        return (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    private func download() async {
        guard let url = info.downloadURL else {
            NSWorkspace.shared.open(info.pageURL)
            return
        }
        downloading = true
        defer { downloading = false }
        do {
            let (temp, response) = try await URLSession.shared.download(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            var dest = downloads.appending(path: url.lastPathComponent)
            var n = 2
            while FileManager.default.fileExists(atPath: dest.path) {
                dest = downloads.appending(path: "\(url.deletingPathExtension().lastPathComponent) \(n).dmg")
                n += 1
            }
            try FileManager.default.moveItem(at: temp, to: dest)
            downloaded = dest
            NSWorkspace.shared.open(dest)
        } catch {
            self.error = "The download didn't finish. You can get it from GitHub instead."
        }
    }
}
