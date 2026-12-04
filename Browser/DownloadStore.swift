import AppKit
import Observation

enum DownloadStatus: String {
    case choosingDestination = "Choose Destination"
    case downloading = "Downloading"
    case paused = "Paused"
    case finished = "Finished"
    case cancelled = "Cancelled"
    case failed = "Failed"

    var label: String {
        switch self {
        case .choosingDestination: String(localized: "Choose Destination")
        case .downloading: String(localized: "Downloading")
        case .paused: String(localized: "Paused")
        case .finished: String(localized: "Finished")
        case .cancelled: String(localized: "Cancelled")
        case .failed: String(localized: "Failed")
        }
    }

    var isActive: Bool { self == .choosingDestination || self == .downloading || self == .paused }
    var needsAttention: Bool { isActive }
}

@MainActor
@Observable
final class DownloadItem: Identifiable {
    let id: UUID
    var name: String
    var status: DownloadStatus = .choosingDestination
    var destinationURL: URL?
    /// HTTP(S) source without credentials; nil for blob, data and file downloads.
    var sourceURL: URL?
    var receivedBytes: Int64 = 0
    /// Nil until the engine knows the size.
    var totalBytes: Int64?
    /// Smoothed transfer rate; nil until a full sampling window has passed.
    var bytesPerSecond: Double?
    /// When the transfer started, or when it finished.
    var date = Date()
    var errorMessage: String?
    var isRetrying = false
    var isPausing = false
    var isResuming = false
    var retainsPauseState = false
    let isPrivate: Bool
    let profileID: UUID?
    @ObservationIgnored private var published: (bytes: Int64, time: TimeInterval)?
    @ObservationIgnored private var rateSample: (bytes: Int64, time: TimeInterval)?

    init(id: UUID = UUID(), name: String, isPrivate: Bool, profileID: UUID? = nil) {
        self.id = id
        self.name = name
        self.isPrivate = isPrivate
        self.profileID = profileID
    }

    var progress: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(1, max(0, Double(receivedBytes) / Double(totalBytes)))
    }

    var secondsRemaining: Double? {
        guard status == .downloading, let totalBytes, let bytesPerSecond, bytesPerSecond > 0 else { return nil }
        return Double(max(0, totalBytes - receivedBytes)) / bytesPerSecond
    }

    /// Engines report every received chunk. Publishing at most four times a second keeps
    /// large transfers from invalidating the downloads UI thousands of times.
    func recordProgress(received: Int64, total: Int64?, at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let total = total.flatMap { $0 > 0 ? $0 : nil }
        guard let last = published, received >= last.bytes else {
            // First sample, or an engine restarted the count after a resume.
            publish(received, total, now)
            rateSample = (received, now)
            bytesPerSecond = nil
            return
        }
        guard total != totalBytes || received == total || now - last.time >= 0.25 else { return }
        publish(received, total, now)
        guard let sample = rateSample, now - sample.time >= 1 else { return }
        let rate = Double(received - sample.bytes) / (now - sample.time)
        bytesPerSecond = bytesPerSecond.map { $0 * 0.5 + rate * 0.5 } ?? rate
        rateSample = (received, now)
    }

    func resetRate() {
        published = nil
        rateSample = nil
        bytesPerSecond = nil
    }

    private func publish(_ received: Int64, _ total: Int64?, _ now: TimeInterval) {
        if receivedBytes != received { receivedBytes = received }
        if totalBytes != total { totalBytes = total }
        published = (received, now)
    }

    var fileIsMissing: Bool {
        guard status == .finished else { return false }
        guard let destinationURL else { return true }
        return !FileManager.default.fileExists(atPath: destinationURL.path)
    }
}

@MainActor
@Observable
final class DownloadStore {
    private let preferences: BrowserPreferences
    private(set) var entries: [DownloadItem] = []
    @ObservationIgnored private var downloads: [UUID: any EngineDownload] = [:]
    @ObservationIgnored private var cancelPanels: [UUID: () -> Void] = [:]
    @ObservationIgnored private var temporaryURLs: [UUID: URL] = [:]
    @ObservationIgnored private var scopedURLs: [UUID: URL] = [:]
    @ObservationIgnored private var replacementApproved: Set<UUID> = []
    @ObservationIgnored private var panelFolders: [UUID: URL] = [:]
    @ObservationIgnored private var panelWindows: [UUID: ObjectIdentifier] = [:]
    /// Download-folder scopes held by transfers saved without a panel.
    @ObservationIgnored private var folderScopes: [UUID: URL] = [:]
    private var operationTokens: [UUID: UUID] = [:]
    private var cancellingIDs: Set<UUID> = []
    @ObservationIgnored private var cancellationSteps: [UUID: Int] = [:]
    @ObservationIgnored private var cancellationWaiters: [UUID: [() -> Void]] = [:]
    /// Finished non-private downloads, kept across launches. Nil keeps the list in memory only.
    @ObservationIgnored private let historyURL: URL?
    static let historyLimit = 200

    init(preferences: BrowserPreferences, directory: URL? = nil) {
        self.preferences = preferences
        historyURL = directory?.appendingPathComponent("downloads.json")
        entries = loadHistory()
    }

    func accept(_ download: any EngineDownload, isPrivate: Bool, profileID: UUID? = nil) {
        guard !downloads.values.contains(where: { $0.id == download.id }) else { return }
        let item = DownloadItem(name: Self.safeFilename(download.suggestedFilename), isPrivate: isPrivate, profileID: profileID)
        item.sourceURL = Self.listedSourceURL(download.sourceURL)
        entries.insert(item, at: 0)
        downloads[item.id] = download
        download.onProgress = { [weak item] received, total in
            guard let item, item.status.isActive else { return }
            item.recordProgress(received: received, total: total)
        }
        download.onDestination = { [weak self] name, completion in
            guard let self else { completion(nil); return }
            self.chooseDestination(id: item.id, suggestedFilename: name, completionHandler: completion)
        }
        download.onFinish = { [weak self] in self?.finish(id: item.id) }
        download.onFailure = { [weak self] error in self?.fail(id: item.id, error: error) }
        download.start()
    }

    func cancel(id: UUID) {
        guard let item = entries.first(where: { $0.id == id }),
              item.status.needsAttention || operationTokens[id] != nil,
              let download = downloads[id], cancellingIDs.insert(id).inserted else { return }
        cancellationSteps[id] = operationTokens.removeValue(forKey: id) == nil ? 1 : 2
        item.isRetrying = false
        item.status = .cancelled
        cancelPanels.removeValue(forKey: id)?()
        download.cancel { [weak self] in self?.finishCancellationStep(id: id) }
    }

    func retry(id: UUID) {
        guard let item = entries.first(where: { $0.id == id }), item.status == .failed,
              operationTokens[id] == nil, let download = downloads[id], download.canRetry else { return }
        let token = beginOperation(id)
        item.isRetrying = true
        download.retry { [weak self] replacement in
            guard let self else {
                replacement?.cancel { replacement?.detach() }
                return
            }
            if self.cancellingIDs.contains(id) {
                self.finishPendingRetryCancellation(id: id, replacement: replacement)
                return
            }
            guard self.finishOperation(id, token) else {
                replacement?.cancel { replacement?.detach() }
                return
            }
            guard let item = self.entries.first(where: { $0.id == id }), item.status == .failed else {
                replacement?.cancel { replacement?.detach() }
                return
            }
            guard let replacement else {
                item.isRetrying = false
                return
            }
            item.isRetrying = false
            self.entries.removeAll { $0.id == id }
            self.release(id: id)
            self.accept(replacement, isPrivate: item.isPrivate, profileID: item.profileID)
        }
    }

    func pause(id: UUID) {
        guard let item = entries.first(where: { $0.id == id }), item.status == .downloading,
              let download = downloads[id], download.canPause, operationTokens[id] == nil else { return }
        let token = beginOperation(id)
        item.isPausing = true
        download.pause { [weak self] result in
            guard let self else { return }
            item.isPausing = false
            if self.cancellingIDs.contains(id) {
                self.finishCancellationStep(id: id)
                return
            }
            guard self.finishOperation(id, token) else { return }
            switch result {
            case .success:
                item.status = .paused
                item.resetRate()
                item.retainsPauseState = true
                item.errorMessage = nil
            case .failure(let error):
                item.status = .failed
                item.errorMessage = String(format: String(localized: "Could not pause the download: %@"), error.localizedDescription)
                // No native resume data means the partial transfer is terminal. Its
                // private staging directory and scoped authorization must not outlive it.
                self.release(id: id)
            }
        }
    }

    func resume(id: UUID) {
        guard let item = entries.first(where: { $0.id == id }), item.status == .paused,
              let download = downloads[id], download.canResume, operationTokens[id] == nil else { return }
        let token = beginOperation(id)
        item.isResuming = true
        item.retainsPauseState = true
        item.errorMessage = nil
        download.resume { [weak self] result in
            guard let self else { return }
            item.isResuming = false
            if self.cancellingIDs.contains(id) {
                self.finishCancellationStep(id: id)
                return
            }
            guard self.finishOperation(id, token) else { return }
            switch result {
            case .success: item.status = .downloading
            case .failure(let error): item.errorMessage = String(format: String(localized: "Could not resume the download: %@"), error.localizedDescription)
            }
        }
    }

    func open(id: UUID) {
        guard let url = finishedFile(id) else { return }
        if !NSWorkspace.shared.open(url) {
            entries.first { $0.id == id }?.errorMessage = String(localized: "The downloaded file could not be opened.")
        }
    }

    func reveal(id: UUID) {
        guard let url = finishedFile(id) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Finished file that is still where the download put it.
    func finishedFile(_ id: UUID) -> URL? {
        guard let item = entries.first(where: { $0.id == id }), item.status == .finished, !item.fileIsMissing else { return nil }
        return item.destinationURL
    }

    func copyFiles(ids: [UUID]) {
        let urls = ids.compactMap(finishedFile)
        guard !urls.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls.map { $0 as NSURL })
    }

    /// Opens the folder new downloads start in.
    func openDownloadsFolder() {
        if let folder = preferences.beginDownloadFolder() {
            NSWorkspace.shared.open(folder)
            preferences.endDownloadFolder(folder)
        } else if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            NSWorkspace.shared.open(downloads)
        }
    }

    func copyLink(id: UUID) {
        guard let url = entries.first(where: { $0.id == id })?.sourceURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([url as NSURL])
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    /// Moves a finished file to the Trash and drops its row.
    func moveToTrash(id: UUID) {
        guard let url = finishedFile(id) else { return }
        NSWorkspace.shared.recycle([url]) { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.entries.first { $0.id == id }?.errorMessage = error.localizedDescription
                } else {
                    self.remove(id: id)
                }
            }
        }
    }

    func canRemove(id: UUID) -> Bool {
        guard let item = entries.first(where: { $0.id == id }) else { return false }
        return !item.status.isActive && operationTokens[id] == nil && !cancellingIDs.contains(id)
    }

    /// Removes one finished, cancelled or failed row. Files stay on disk.
    func remove(id: UUID) {
        guard canRemove(id: id) else { return }
        entries.removeAll { $0.id == id }
        release(id: id)
        saveHistory()
    }

    func removeCompleted() {
        let ids = entries.filter { ($0.status == .finished || $0.status == .cancelled) && canRemove(id: $0.id) }.map(\.id)
        entries.removeAll { ids.contains($0.id) }
        ids.forEach { release(id: $0) }
        saveHistory()
    }

    /// Clearing a profile's history also forgets its download rows from that period.
    func clearHistory(profileID: UUID, since: Date = .distantPast) {
        let ids = entries.filter { $0.profileID == profileID && $0.date >= since && canRemove(id: $0.id) }.map(\.id)
        guard !ids.isEmpty else { return }
        entries.removeAll { ids.contains($0.id) }
        ids.forEach { release(id: $0) }
        saveHistory()
    }

    var activeCount: Int { entries.filter { $0.status.needsAttention || operationTokens[$0.id] != nil || cancellingIDs.contains($0.id) }.count }
    /// Combined progress of running and paused transfers; nil when any size is unknown.
    var overallProgress: Double? {
        let running = entries.filter { $0.status == .downloading || $0.status == .paused }
        let totals = running.compactMap(\.totalBytes)
        guard !running.isEmpty, totals.count == running.count else { return nil }
        let total = totals.reduce(0, +)
        guard total > 0 else { return nil }
        return min(1, Double(running.map(\.receivedBytes).reduce(0, +)) / Double(total))
    }
    func canRetry(id: UUID) -> Bool { operationTokens[id] == nil && downloads[id]?.canRetry == true }
    func canPause(id: UUID) -> Bool { operationTokens[id] == nil && downloads[id]?.canPause == true }
    func canResume(id: UUID) -> Bool { operationTokens[id] == nil && downloads[id]?.canResume == true }

    static func quitWarning(activeCount: Int) -> (title: String, message: String)? {
        switch activeCount {
        case 0: nil
        case 1: (String(localized: "A download is in progress"), String(localized: "Quitting cancels it and waits for it to stop. Finished files stay on disk."))
        default: (String(format: String(localized: "%@ downloads are in progress"), "\(activeCount)"), String(localized: "Quitting cancels unfinished downloads and waits for them to stop. Finished files stay on disk."))
        }
    }

    private func chooseDestination(id: UUID, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard let item = entries.first(where: { $0.id == id }), item.status.isActive,
              let download = downloads[id] else { completionHandler(nil); return }
        if let temporary = temporaryURLs[id], item.destinationURL != nil {
            completionHandler(temporary)
            return
        }
        guard preferences.asksDownloadLocation else {
            item.name = Self.safeFilename(suggestedFilename)
            let folder = preferences.beginDownloadFolder()
            if let folder { folderScopes[id] = folder }
            else if preferences.downloadFolderName != nil { item.errorMessage = preferences.errorMessage }
            guard let directory = folder ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
                item.status = .failed
                item.errorMessage = String(localized: "The Downloads folder is unavailable.")
                completionHandler(nil)
                release(id: id)
                return
            }
            approve(Self.availableURL(for: directory.appendingPathComponent(item.name)), for: item, download: download,
                    completionHandler: completionHandler)
            return
        }
        // One save sheet per window, so a page can't stack an endless queue of them.
        if let window = download.window, panelWindows.values.contains(ObjectIdentifier(window)) {
            item.status = .cancelled
            item.errorMessage = String(localized: "Another download in this window is waiting for a location.")
            completionHandler(nil)
            release(id: id)
            return
        }
        item.name = Self.safeFilename(suggestedFilename)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = item.name
        if let folder = preferences.beginDownloadFolder() {
            panel.directoryURL = folder
            panelFolders[id] = folder
        } else {
            panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            if preferences.downloadFolderName != nil { item.errorMessage = preferences.errorMessage }
        }
        panel.canCreateDirectories = true
        panel.title = String(localized: "Save Download")
        cancelPanels[id] = {
            panel.cancel(nil)
            completionHandler(nil)
        }
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] result in
            guard let self else { return }
            self.panelWindows.removeValue(forKey: id)
            let folder = self.panelFolders.removeValue(forKey: id)
            defer { if let folder { self.preferences.endDownloadFolder(folder) } }
            guard self.cancelPanels.removeValue(forKey: id) != nil else { return }
            guard result == .OK, let destination = panel.url, destination.isFileURL, item.status.isActive else {
                item.status = .cancelled
                completionHandler(nil)
                self.release(id: id)
                return
            }
            item.errorMessage = nil
            self.approve(destination, for: item, download: download, completionHandler: completionHandler)
        }
        if let window = download.window {
            panelWindows[id] = ObjectIdentifier(window)
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else { panel.begin(completionHandler: finish) }
    }

    private func approve(_ destination: URL, for item: DownloadItem, download: any EngineDownload,
                         completionHandler: @escaping (URL?) -> Void) {
        let id = item.id
        item.destinationURL = destination
        item.name = destination.lastPathComponent
        item.sourceURL = item.sourceURL ?? Self.listedSourceURL(download.sourceURL)
        if destination.startAccessingSecurityScopedResource() { scopedURLs[id] = destination }
        if FileManager.default.fileExists(atPath: destination.path) { replacementApproved.insert(id) }
        do {
            // Keep the approved filename for the engine's file-type checks, but
            // stage bytes separately so a failed transfer preserves an existing file.
            temporaryURLs[id] = try Self.makeStagingURL(for: destination)
            item.status = .downloading
            completionHandler(temporaryURLs[id])
        } catch {
            item.status = .failed
            item.errorMessage = String(format: String(localized: "Could not prepare the download: %@"), error.localizedDescription)
            completionHandler(nil)
            release(id: id)
        }
    }

    private func finish(id: UUID) {
        guard !cancellingIDs.contains(id) else { return }
        guard let item = entries.first(where: { $0.id == id }), item.status == .downloading,
              let temporary = temporaryURLs[item.id], let destination = item.destinationURL else { return }
        do {
            do {
                try Self.finalizeDownload(from: temporary, to: destination, replacementApproved: replacementApproved.contains(item.id))
            } catch CocoaError.fileWriteFileExists {
                // Another file took the name during the transfer; keep both rather than discard these bytes.
                let available = Self.availableURL(for: destination)
                try FileManager.default.moveItem(at: temporary, to: available)
                item.destinationURL = available
                item.name = available.lastPathComponent
            }
            item.status = .finished
            item.retainsPauseState = false
            item.date = Date()
            item.sourceURL = item.sourceURL ?? Self.listedSourceURL(downloads[item.id]?.sourceURL)
            if let size = try? item.destinationURL?.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                item.totalBytes = Int64(size)
                item.receivedBytes = Int64(size)
            } else if let total = item.totalBytes { item.receivedBytes = total }
            item.bytesPerSecond = nil
        } catch {
            item.status = .failed
            item.errorMessage = String(format: String(localized: "Could not save the download: %@"), error.localizedDescription)
        }
        release(id: item.id)
        saveHistory()
    }

    static func makeStagingURL(for destination: URL) throws -> URL {
        let manager = FileManager.default
        let directory = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                        appropriateFor: destination.deletingLastPathComponent(), create: true)
        return directory.appendingPathComponent(destination.lastPathComponent)
    }

    /// "name 2.ext", "name 3.ext", … like Finder.
    static func availableURL(for url: URL) -> URL {
        let folder = url.deletingLastPathComponent(), base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        var candidate = url, number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)")
            number += 1
        }
        return candidate
    }

    static func finalizeDownload(from temporary: URL, to destination: URL, replacementApproved: Bool) throws {
        if replacementApproved, FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary, options: .usingNewMetadataOnly)
        } else {
            // A newly created collision fails instead of replacing an unapproved file.
            try FileManager.default.moveItem(at: temporary, to: destination)
        }
    }

    private func fail(id: UUID, error: Error) {
        guard let item = entries.first(where: { $0.id == id }) else { return }
        guard !cancellingIDs.contains(id), item.status != .cancelled else { return }
        if item.isRetrying { return }
        if operationTokens.removeValue(forKey: id) != nil {
            item.isPausing = false
            item.isResuming = false
        }
        if downloads[id]?.canResume == true {
            item.status = .paused
            item.resetRate()
            item.isResuming = false
            item.errorMessage = item.retainsPauseState
                ? String(format: String(localized: "Could not resume the download: %@"), error.localizedDescription)
                : error.localizedDescription
            item.retainsPauseState = true
        } else if item.status != .cancelled {
            item.status = .failed
            item.errorMessage = error.localizedDescription
            release(id: id, retainingDownload: downloads[id]?.canRetry == true)
        }
    }

    func cancelAll() async {
        for id in entries.map(\.id) where entries.contains(where: { $0.id == id && ($0.status.needsAttention || operationTokens[id] != nil || cancellingIDs.contains(id)) }) {
            if !cancellingIDs.contains(id) { cancel(id: id) }
            await waitForCancellation(id: id)
        }
    }

    private func release(id: UUID, retainingDownload: Bool = false) {
        operationTokens.removeValue(forKey: id)
        cancelPanels.removeValue(forKey: id)?()
        panelWindows.removeValue(forKey: id)
        if !retainingDownload { downloads.removeValue(forKey: id)?.detach() }
        // Each staging URL owns a unique private directory. Engines report completion
        // or cancellation only after their file work has stopped.
        if let temporary = temporaryURLs.removeValue(forKey: id) {
            try? FileManager.default.removeItem(at: temporary.deletingLastPathComponent())
        }
        scopedURLs.removeValue(forKey: id)?.stopAccessingSecurityScopedResource()
        folderScopes.removeValue(forKey: id).map(preferences.endDownloadFolder)
        replacementApproved.remove(id)
    }

    private func beginOperation(_ id: UUID) -> UUID {
        let token = UUID()
        operationTokens[id] = token
        return token
    }

    private func finishOperation(_ id: UUID, _ token: UUID) -> Bool {
        guard operationTokens[id] == token else { return false }
        operationTokens.removeValue(forKey: id)
        return true
    }

    private func waitForCancellation(id: UUID) async {
        guard cancellingIDs.contains(id) else { return }
        await withCheckedContinuation { continuation in
            cancellationWaiters[id, default: []].append { continuation.resume() }
        }
    }

    private func finishPendingRetryCancellation(id: UUID, replacement: (any EngineDownload)?) {
        guard let replacement else { finishCancellationStep(id: id); return }
        replacement.cancel { [weak self, replacement] in
            replacement.detach()
            self?.finishCancellationStep(id: id)
        }
    }

    private func finishCancellationStep(id: UUID) {
        guard let steps = cancellationSteps[id] else { return }
        guard steps > 1 else {
            cancellationSteps.removeValue(forKey: id)
            cancellingIDs.remove(id)
            release(id: id)
            let waiters = cancellationWaiters.removeValue(forKey: id) ?? []
            waiters.forEach { $0() }
            return
        }
        cancellationSteps[id] = steps - 1
    }

    /// Only HTTP(S) addresses are shown, copied or kept; credentials and fragments are dropped.
    static func listedSourceURL(_ url: URL?) -> URL? {
        guard let url, ["http", "https"].contains(url.scheme?.lowercased()),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.host?.isEmpty == false else { return nil }
        components.user = nil
        components.password = nil
        components.fragment = nil
        return components.url
    }

    private struct HistoryRecord: Codable {
        var id: UUID
        var name: String
        var path: String
        var sourceURL: String?
        var bytes: Int64?
        var date: Date
        var profileID: UUID?
    }

    private struct HistoryFile: Codable {
        var version = 1
        var downloads: [HistoryRecord]
    }

    private func loadHistory() -> [DownloadItem] {
        guard let historyURL, let data = try? Data(contentsOf: historyURL) else { return [] }
        guard let file = try? JSONDecoder().decode(HistoryFile.self, from: data), file.version == 1 else {
            // Keep an unreadable list aside instead of overwriting it on the next save.
            _ = try? PersistenceFile.preserve(data, in: historyURL.deletingLastPathComponent(), prefix: "downloads-unreadable")
            return []
        }
        return file.downloads.prefix(Self.historyLimit).map { record in
            let item = DownloadItem(id: record.id, name: Self.safeFilename(record.name), isPrivate: false, profileID: record.profileID)
            item.status = .finished
            item.destinationURL = URL(fileURLWithPath: record.path)
            item.sourceURL = Self.listedSourceURL(record.sourceURL.flatMap(URL.init(string:)))
            item.totalBytes = record.bytes
            item.receivedBytes = record.bytes ?? 0
            item.date = record.date
            return item
        }
    }

    private func saveHistory() {
        guard let historyURL else { return }
        let records = entries.filter { $0.status == .finished && !$0.isPrivate }.prefix(Self.historyLimit).compactMap { item in
            item.destinationURL.map {
                HistoryRecord(id: item.id, name: item.name, path: $0.path, sourceURL: item.sourceURL?.absoluteString,
                              bytes: item.totalBytes, date: item.date, profileID: item.profileID)
            }
        }
        try? PersistenceFile.save(HistoryFile(downloads: Array(records)), to: historyURL)
    }

    static func safeFilename(_ suggested: String) -> String {
        let component = suggested.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? ""
        let name = component.components(separatedBy: .controlCharacters).joined()
            .replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != ".." else { return "Download" }
        var bytes = 0
        let prefix = name.prefix { character in
            bytes += String(character).utf8.count
            return bytes <= 200
        }
        return prefix.isEmpty ? "Download" : String(prefix)
    }
}
