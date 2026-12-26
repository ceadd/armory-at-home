import ArmoryKit
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Receipts and documents for any item: list, Quick Look, drop or pick to add.
struct DocumentList: View {
    let documents: [FileAttachment]
    let attach: (FileAttachment) -> Void
    @Environment(\.modelContext) private var context
    @State private var previewURL: URL?
    @State private var importing = false
    @State private var error: String?
    @State private var dropTargeted = false
    @State private var pendingRemoval: FileAttachment?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(documents.filter { !$0.isGone }) { doc in
                HStack(spacing: 8) {
                    Image(systemName: doc.filename.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "photo")
                        .foregroundStyle(.red)
                        .accessibilityHidden(true)
                    Button(doc.filename.isEmpty ? "Document" : doc.filename) { previewURL = Attachments.temporaryURL(for: doc) }
                        .buttonStyle(.link)
                        .lineLimit(1)
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: Int64(doc.byteCount), countStyle: .file))
                        .font(.caption).foregroundStyle(.secondary)
                    Button { pendingRemoval = doc } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Remove this document")
                        .accessibilityLabel("Remove \(doc.filename)")
                }
                .contextMenu {
                    Button("Quick Look") { previewURL = Attachments.temporaryURL(for: doc) }
                    Button("Remove…", role: .destructive) { pendingRemoval = doc }
                }
            }
            Button { importing = true } label: {
                VStack(spacing: 4) {
                    Image(systemName: "doc.badge.plus").font(.system(size: 20))
                    Text(documents.isEmpty ? "Drop receipts here" : "Drop more here").font(.callout)
                    Text("or click to choose PDFs or photos").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 74)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .background(RoundedRectangle(cornerRadius: 10).strokeBorder(style: StrokeStyle(lineWidth: dropTargeted ? 2 : 1, dash: [5]))
                .foregroundStyle(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.5)))
            .accessibilityLabel("Add receipts or documents")
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls); return true } isTargeted: { dropTargeted = $0 }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { add(urls) }
        }
        .quickLookPreview($previewURL)
        .confirmationDialog("Remove \(pendingRemoval?.filename ?? "this document")?",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            presenting: pendingRemoval) { doc in
            Button("Remove", role: .destructive) {
                pendingRemoval = nil
                guard !doc.isGone else { return }
                ArmoryLog.library.notice("Deleting document \(doc.id, privacy: .public)")
                context.delete(doc)
                context.saveOrAlert()
            }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { _ in Text("It's deleted from Armory At Home. The original file isn't touched.") }
        .alert("Couldn't add document", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func add(_ urls: [URL]) {
        ArmoryLog.library.notice("Adding \(urls.count, privacy: .public) documents")
        for url in urls {
            do {
                let a = try Attachments.make(from: url, kind: .document)
                context.insert(a)
                attach(a)
            } catch {
                self.error = error.localizedDescription
            }
        }
        context.saveOrAlert()
    }
}
