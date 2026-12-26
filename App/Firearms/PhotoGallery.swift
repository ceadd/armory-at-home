import ArmoryKit
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A firearm's photos: large view, and a strip you can drag to reorder (the first one is the cover).
struct PhotoGallery: View {
    let firearm: Firearm
    @Environment(\.modelContext) private var context
    @State private var selectedID: UUID?
    @State private var importing = false
    @State private var error: String?
    @State private var dropTargeted = false
    @State private var reorderTarget: UUID?
    @State private var pendingRemoval: FileAttachment?
    @State private var previewURL: URL?
    @State private var previewURLs: [URL] = []

    /// Marks drags that come from our own thumbnails.
    private static let dragPrefix = "armory-photo:"

    var body: some View {
        let photos = firearm.isGone ? [] : firearm.photos.filter { !$0.isGone }
        let current = photos.first { $0.id == selectedID } ?? photos.first
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let current {
                    large(current, photos: photos)
                } else {
                    emptyState
                }
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
            .frame(width: 280, height: 160)
            .dropDestination(for: URL.self) { urls, _ in add(urls); return true } isTargeted: { dropTargeted = $0 }

            if let current {
                strip(photos, currentID: current.id)
                HStack(spacing: 8) {
                    Button("Make Cover") { move(current.id, to: 0) }
                        .disabled(current.id == photos.first?.id)
                    Button("Remove Photo…", role: .destructive) { pendingRemoval = current }
                }
                .controlSize(.small)
                if photos.count > 1 {
                    Text("Drag the small photos to reorder. The first is the cover.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 280, alignment: .leading)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { add(urls) }
        }
        .alert("Couldn't add photo", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        .confirmationDialog("Remove this photo?", isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            presenting: pendingRemoval) { photo in
            Button("Remove Photo", role: .destructive) { remove(photo) }
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { _ in
            Text("It's deleted from Armory At Home. The original file you added isn't touched.")
        }
        .quickLookPreview($previewURL, in: previewURLs)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 26))
            Text("Drop photos here").font(.callout)
            Button("Add Photos…") { importing = true }.controlSize(.small)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5])).foregroundStyle(.tertiary))
    }

    private func large(_ photo: FileAttachment, photos: [FileAttachment]) -> some View {
        let number = (photos.firstIndex { $0.id == photo.id } ?? 0) + 1
        return Color.clear
            .overlay { AttachmentImage(data: photo.isGone ? nil : photo.contents, cacheKey: "\(photo.id.uuidString)-\(photo.byteCount)") }
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .onTapGesture { open(photo, all: photos) }
            .help("Click to see it full size")
            .accessibilityElement()
            .accessibilityLabel("Photo \(number) of \(photos.count)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open(photo, all: photos) }
            .contextMenu { menu(for: photo, photos: photos) }
    }

    private func strip(_ photos: [FileAttachment], currentID: UUID) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { i, photo in
                    thumbnail(photo, position: i, photos: photos, selected: photo.id == currentID)
                }
                Button { importing = true } label: {
                    Image(systemName: "plus")
                        .frame(width: 48, height: 48)
                        .background(RoundedRectangle(cornerRadius: 8).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])).foregroundStyle(.secondary))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Add photos")
                .accessibilityLabel("Add photos")
            }
            .padding(.top, 6)
            .padding(.horizontal, 2)
        }
    }

    private func thumbnail(_ photo: FileAttachment, position: Int, photos: [FileAttachment], selected: Bool) -> some View {
        Color.clear
            .frame(width: 48, height: 48)
            .overlay { AttachmentImage(data: photo.isGone ? nil : photo.thumbnail ?? photo.contents) }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(
                reorderTarget == photo.id ? Color.accentColor : (selected ? Color.accentColor : Color.secondary.opacity(0.3)),
                lineWidth: reorderTarget == photo.id ? 3 : (selected ? 2 : 1)))
            .overlay(alignment: .bottom) {
                if position == 0 {
                    Text("Cover").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 4).background(.black.opacity(0.65), in: Capsule()).padding(.bottom, 2)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture { selectedID = photo.id }
            .draggable(Self.dragPrefix + photo.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let item = items.first, item.hasPrefix(Self.dragPrefix),
                      let id = UUID(uuidString: String(item.dropFirst(Self.dragPrefix.count))) else { return false }
                move(id, to: position)
                return true
            } isTargeted: { inside in
                if inside { reorderTarget = photo.id } else if reorderTarget == photo.id { reorderTarget = nil }
            }
            .contextMenu { menu(for: photo, photos: photos) }
            .overlay(alignment: .topTrailing) {
                Button { pendingRemoval = photo } label: {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.7))
                        .font(.system(size: 15))
                }
                .buttonStyle(.plain)
                .offset(x: 5, y: -5)
                .help("Remove photo")
                .accessibilityLabel("Remove photo \(position + 1)")
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(position == 0 ? "Photo 1, cover" : "Photo \(position + 1)")
    }

    @ViewBuilder private func menu(for photo: FileAttachment, photos: [FileAttachment]) -> some View {
        let position = photos.firstIndex { $0.id == photo.id } ?? 0
        Button("View Full Size") { open(photo, all: photos) }
        Button("Make Cover Photo") { move(photo.id, to: 0) }.disabled(position == 0)
        Button("Move Left") { move(photo.id, to: position - 1) }.disabled(position == 0)
        Button("Move Right") { move(photo.id, to: position + 1) }.disabled(position >= photos.count - 1)
        Button("Add Photos…") { importing = true }
        Divider()
        Button("Remove Photo…", role: .destructive) { pendingRemoval = photo }
    }

    private func add(_ urls: [URL]) {
        guard !firearm.isGone else { return }
        ArmoryLog.library.notice("Adding \(urls.count, privacy: .public) photos to firearm \(firearm.id, privacy: .public)")
        for url in urls {
            do {
                let a = try Attachments.make(from: url, kind: .photo)
                a.sortOrder = firearm.nextPhotoOrder
                context.insert(a)
                a.firearm = firearm
            } catch {
                self.error = error.localizedDescription
            }
        }
        context.saveOrAlert()
    }

    private func move(_ id: UUID, to index: Int) {
        reorderTarget = nil
        guard !firearm.isGone else { return }
        firearm.movePhoto(id, to: index)
        selectedID = id
        context.saveOrAlert()
    }

    private func remove(_ photo: FileAttachment) {
        pendingRemoval = nil
        selectedID = nil
        guard !firearm.isGone, !photo.isGone else { return }
        ArmoryLog.library.notice("Deleting photo \(photo.id, privacy: .public)")
        firearm.removePhoto(photo, in: context)
        context.saveOrAlert()
    }

    /// Opens Quick Look (zoom, arrow keys between photos).
    private func open(_ photo: FileAttachment, all: [FileAttachment]) {
        previewURLs = all.compactMap { Attachments.temporaryURL(for: $0) }
        previewURL = Attachments.temporaryURL(for: photo)
    }
}
