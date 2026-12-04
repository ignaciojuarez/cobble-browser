import AppKit
import QuickLook
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct DownloadsPanel: View {
    @Bindable var store: DownloadStore

    var body: some View {
        DownloadsView(store: store)
            .frame(width: 360, height: 400)
    }
}

/// Finished rows open on double-click, show Quick Look on Space and drag out as files.
struct DownloadsView: View {
    @Bindable var store: DownloadStore
    @State private var selection: Set<UUID> = []
    @State private var quickLookURL: URL?
    @FocusState private var listFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Downloads").font(.headline)
                Spacer()
                Button { store.openDownloadsFolder() } label: { Image(systemName: "folder") }
                    .buttonStyle(.borderless)
                    .help(String(localized: "Show Downloads Folder"))
                    .accessibilityLabel(String(localized: "Show Downloads Folder"))
                Button("Clear") { store.removeCompleted() }
                    .buttonStyle(.borderless)
                    .disabled(!store.entries.contains { ($0.status == .finished || $0.status == .cancelled) && store.canRemove(id: $0.id) })
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
            List(selection: $selection) {
                ForEach(store.entries) { item in
                    DownloadRow(item: item, store: store)
                        .tag(item.id)
                        .listRowSeparator(.hidden)
                        .onDrag {
                            guard let url = store.finishedFile(item.id) else { return NSItemProvider() }
                            return NSItemProvider(object: url as NSURL)
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .focused($listFocused)
            .contextMenu(forSelectionType: UUID.self) { ids in
                menu(for: ids)
            } primaryAction: { ids in
                ids.forEach(store.open)
            }
            .onKeyPress(.space) {
                guard quickLookURL == nil else { quickLookURL = nil; return .handled }
                quickLookURL = selection.lazy.compactMap(store.finishedFile).first
                return quickLookURL == nil ? .ignored : .handled
            }
            .onChange(of: selection) {
                // Like Finder, an open preview follows the selection.
                if quickLookURL != nil { quickLookURL = selection.lazy.compactMap(store.finishedFile).first }
            }
            .onDeleteCommand { selection.forEach(store.remove) }
            .quickLookPreview($quickLookURL)
            .overlay {
                if store.entries.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle").font(.largeTitle).foregroundStyle(.tertiary)
                        Text("No downloads").foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .onAppear { listFocused = true }
    }

    @ViewBuilder private func menu(for ids: Set<UUID>) -> some View {
        let items = store.entries.filter { ids.contains($0.id) }
        let files = items.compactMap { store.finishedFile($0.id) }
        if !files.isEmpty {
            Button("Open") { items.forEach { store.open(id: $0.id) } }
            Button("Show in Finder") { items.forEach { store.reveal(id: $0.id) } }
            if files.count == 1 { Button("Quick Look") { quickLookURL = files[0] } }
            Divider()
        }
        if items.count == 1, let item = items.first {
            if item.status == .downloading, store.canPause(id: item.id), !item.isPausing {
                Button("Pause") { store.pause(id: item.id) }
            }
            if item.status == .paused, store.canResume(id: item.id), !item.isResuming {
                Button("Resume") { store.resume(id: item.id) }
            }
            if item.status == .failed, !item.isRetrying, store.canRetry(id: item.id) {
                Button("Retry") { store.retry(id: item.id) }
            }
            if item.status.needsAttention || item.isRetrying {
                Button("Cancel Download") { store.cancel(id: item.id) }
            }
            if item.sourceURL != nil { Button("Copy Link") { store.copyLink(id: item.id) } }
        }
        if !files.isEmpty { Button(files.count == 1 ? String(localized: "Copy File") : String(localized: "Copy Files")) { store.copyFiles(ids: items.map(\.id)) } }
        let removable = items.filter { store.canRemove(id: $0.id) }
        if !removable.isEmpty || !files.isEmpty { Divider() }
        if !files.isEmpty { Button("Move to Trash") { items.forEach { store.moveToTrash(id: $0.id) } } }
        if !removable.isEmpty { Button("Remove from List") { removable.forEach { store.remove(id: $0.id) } } }
    }
}

private struct DownloadRow: View {
    let item: DownloadItem
    let store: DownloadStore

    var body: some View {
        HStack(spacing: 10) {
            DownloadThumbnail(item: item)
                .frame(width: 32, height: 32)
                .opacity(item.fileIsMissing ? 0.5 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(item.name).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(item.fileIsMissing ? .secondary : .primary)
                    if item.isPrivate {
                        Image(systemName: "hand.raised.fill").font(.caption2).foregroundStyle(.secondary)
                            .help(String(localized: "Private download"))
                    }
                }
                if item.status == .downloading || item.status == .paused {
                    if let progress = item.progress {
                        ProgressView(value: progress).controlSize(.small)
                    } else {
                        ProgressView().progressViewStyle(.linear).controlSize(.small)
                    }
                }
                Text(DownloadDetail.text(for: item))
                    .font(.caption)
                    .foregroundStyle(item.status == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 4)
            actions
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .help(item.errorMessage.map { item.name + "\n" + $0 } ?? item.name)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 2) {
            switch item.status {
            case .downloading:
                if item.isPausing { ProgressView().controlSize(.mini) }
                else if store.canPause(id: item.id) { icon("pause.circle.fill", String(localized: "Pause")) { store.pause(id: item.id) } }
                icon("xmark.circle.fill", String(localized: "Cancel")) { store.cancel(id: item.id) }
            case .paused:
                if item.isResuming { ProgressView().controlSize(.mini) }
                else { icon("play.circle.fill", String(localized: "Resume")) { store.resume(id: item.id) }.disabled(!store.canResume(id: item.id)) }
                icon("xmark.circle.fill", String(localized: "Cancel")) { store.cancel(id: item.id) }
            case .choosingDestination:
                icon("xmark.circle.fill", String(localized: "Cancel")) { store.cancel(id: item.id) }
            case .failed:
                if item.isRetrying { icon("xmark.circle.fill", String(localized: "Cancel")) { store.cancel(id: item.id) } }
                else if store.canRetry(id: item.id) { icon("arrow.clockwise.circle.fill", String(localized: "Retry")) { store.retry(id: item.id) } }
            case .finished:
                if !item.fileIsMissing {
                    icon("magnifyingglass.circle.fill", String(localized: "Show in Finder")) { store.reveal(id: item.id) }
                }
            case .cancelled:
                EmptyView()
            }
        }
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16)).symbolRenderingMode(.hierarchical)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Row subtitles such as "45.2 MB of 120 MB · 3.1 MB/s · 25 sec left" or "120 MB · example.com · 5 min. ago".
@MainActor enum DownloadDetail {
    static func text(for item: DownloadItem, now: Date = Date()) -> String {
        if item.isRetrying { return String(localized: "Retrying…") }
        let host = item.sourceURL?.host(percentEncoded: false)
        switch item.status {
        case .downloading, .paused:
            var parts = [bytes(item)]
            if item.status == .paused {
                parts.insert(item.errorMessage ?? DownloadStatus.paused.label, at: 0)
            } else if let speed = item.bytesPerSecond {
                parts.append(String(format: String(localized: "%@/s"), size(Int64(speed))))
                if let seconds = item.secondsRemaining { parts.append(String(format: String(localized: "%@ left"), duration(seconds))) }
            }
            return parts.joined(separator: " · ")
        case .finished:
            if let error = item.errorMessage { return error }
            var parts = item.fileIsMissing ? [String(localized: "Moved or deleted")] : item.totalBytes.map { [size($0)] } ?? []
            if let host { parts.append(host) }
            parts.append(item.date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
            return parts.joined(separator: " · ")
        case .failed, .cancelled, .choosingDestination:
            return item.errorMessage ?? [item.status.label, host].compactMap { $0 }.joined(separator: " · ")
        }
    }

    static func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

    private static func bytes(_ item: DownloadItem) -> String {
        guard let total = item.totalBytes else { return size(item.receivedBytes) }
        return String(format: String(localized: "%1$@ of %2$@"), size(item.receivedBytes), size(total))
    }

    static func duration(_ seconds: Double) -> String {
        let rounded = seconds < 60 ? max(1, seconds.rounded(.up)) : (seconds / 60).rounded(.up) * 60
        return Duration.seconds(rounded).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 1))
    }
}

/// Quick Look content thumbnails for finished files; file-type icons otherwise.
private struct DownloadThumbnail: View {
    let item: DownloadItem
    @Environment(\.displayScale) private var displayScale
    @State private var thumbnail: NSImage?

    var body: some View {
        let file = item.status == .finished && !item.fileIsMissing ? item.destinationURL : nil
        Group {
            if let thumbnail, file != nil {
                Image(nsImage: thumbnail).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                Image(nsImage: Self.icon(file: file, name: item.name)).resizable().scaledToFit()
            }
        }
        .task(id: file) {
            thumbnail = nil
            guard let file else { return }
            thumbnail = await DownloadThumbnails.image(for: file, date: item.date, scale: displayScale)
        }
    }

    private static func icon(file: URL?, name: String) -> NSImage {
        if let file { return NSWorkspace.shared.icon(forFile: file.path) }
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: (name as NSString).pathExtension) ?? .data)
    }
}

@MainActor enum DownloadThumbnails {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 200
        return cache
    }()

    /// Nil when Quick Look has no content preview for the file (archives, disk images, …).
    static func image(for url: URL, date: Date, scale: CGFloat) async -> NSImage? {
        let key = "\(url.path)\u{0}\(date.timeIntervalSinceReferenceDate)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 64, height: 64),
                                                   scale: max(1, scale), representationTypes: .thumbnail)
        let image: CGImage? = await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.cgImage)
            }
        }
        guard let image else { return nil }
        let thumbnail = NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / max(1, scale),
                                                              height: CGFloat(image.height) / max(1, scale)))
        cache.setObject(thumbnail, forKey: key)
        return thumbnail
    }
}

/// The sidebar button: an arrow inside a progress ring while files download.
struct DownloadsButtonLabel: View {
    let store: DownloadStore
    let symbol: String

    var body: some View {
        if let progress = store.overallProgress {
            ZStack {
                Circle().stroke(.secondary.opacity(0.3), lineWidth: 2)
                Circle().trim(from: 0, to: max(0.02, progress))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "arrow.down").font(.system(size: 7, weight: .bold))
            }
            .frame(width: 15, height: 15)
            .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
        } else if store.activeCount > 0 {
            ProgressView().controlSize(.small)
        } else {
            Image(systemName: symbol)
        }
    }
}
