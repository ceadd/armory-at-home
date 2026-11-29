import ArmoryKit
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Photo area for a firearm: big cover image, thumbnails, drop to add.
struct PhotoGallery: View {
    let firearm: Firearm
    @Environment(\.modelContext) private var context
    @State private var index = 0
    @State private var importing = false
    @State private var error: String?
    @State private var dropTargeted = false
    @State private var previewURL: URL?
    @State private var previewURLs: [URL] = []

    var body: some View {
        let photos = firearm.photos
        VStack(spacing: 8) {
            ZStack {
                if photos.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle.angled").font(.system(size: 26))
                        Text("Drop photos here").font(.callout)
                        Button("Add Photos…") { importing = true }.controlSize(.small)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5])).foregroundStyle(.tertiary))
                } else {
                    let current = photos[min(index, photos.count - 1)]
                    AttachmentImage(data: current.data)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .contentShape(Rectangle())
                        .onTapGesture { open(current, all: photos) }
                        .help("Click to see it full size")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { open(current, all: photos) }
                        .contextMenu {
                            Button("View Full Size") { open(current, all: photos) }
                            Button("Make Cover Photo") { makeCover(current) }
                            Button("Add Photos…") { importing = true }
                            Divider()
                            Button("Delete Photo", role: .destructive) { delete(current) }
                        }
                        .accessibilityLabel("Photo \(min(index, photos.count - 1) + 1) of \(photos.count)")
                }
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .frame(width: 280, height: 160)
            if photos.count > 1 {
                HStack(spacing: 6) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { i, p in
                        Button { index = i } label: {
                            AttachmentImage(data: p.thumbnail)
                                .frame(width: 34, height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(i == index ? Color.accentColor : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Show photo \(i + 1)")
                    }
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            add(urls)
            return true
        } isTargeted: { dropTargeted = $0 }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { add(urls) }
        }
        .alert("Couldn't add photo", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        .quickLookPreview($previewURL, in: previewURLs)
        .onKeyPress(.leftArrow) { index = max(index - 1, 0); return .handled }
        .onKeyPress(.rightArrow) { index = min(index + 1, max(photos.count - 1, 0)); return .handled }
    }

    private func add(_ urls: [URL]) {
        for url in urls {
            do {
                let a = try Attachments.make(from: url, kind: .photo)
                context.insert(a)
                a.firearm = firearm
            } catch {
                self.error = error.localizedDescription
            }
        }
        context.saveOrAlert()
    }

    /// Opens Quick Look (zoom, arrow keys between photos).
    private func open(_ photo: FileAttachment, all: [FileAttachment]) {
        previewURLs = all.compactMap { Attachments.temporaryURL(for: $0) }
        previewURL = Attachments.temporaryURL(for: photo)
    }

    private func makeCover(_ photo: FileAttachment) {
        let earliest = firearm.photos.map(\.addedAt).min() ?? .now
        photo.addedAt = earliest.addingTimeInterval(-1)
        index = 0
        context.saveOrAlert()
    }

    private func delete(_ photo: FileAttachment) {
        context.delete(photo)
        index = 0
        context.saveOrAlert()
    }
}

/// Receipts and documents for any item: list, Quick Look, drop or pick to add.
struct DocumentList: View {
    let documents: [FileAttachment]
    let attach: (FileAttachment) -> Void
    @Environment(\.modelContext) private var context
    @State private var previewURL: URL?
    @State private var importing = false
    @State private var error: String?
    @State private var dropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(documents) { doc in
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
                }
                .contextMenu {
                    Button("Quick Look") { previewURL = Attachments.temporaryURL(for: doc) }
                    Button("Delete", role: .destructive) { context.delete(doc); context.saveOrAlert() }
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
        .alert("Couldn't add document", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private func add(_ urls: [URL]) {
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
