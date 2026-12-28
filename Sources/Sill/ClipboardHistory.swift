import AppKit
import Combine

/// Watches the system pasteboard and keeps a history of what you copy —
/// text and (optionally) images — with pinning, and (optionally) saved
/// across restarts.
///
/// `NSPasteboard` needs no permission to read. It can only ever see what's
/// copied while Sill is running.
///
/// Privacy: anything a password manager marks as concealed or transient
/// (the standard `org.nspasteboard.ConcealedType` / `TransientType` markers
/// that 1Password, Bitwarden, Keychain Access, etc. set) is never recorded,
/// and never written to disk.
final class ClipboardHistory: ObservableObject {
    struct Item: Identifiable, Codable, Equatable {
        let id: UUID
        var text: String?
        /// Saved as a PNG file next to the history (see `storeURL`); only
        /// the file name lives here.
        var imageFile: String?
        var imageSize: CGSize?
        var pinned: Bool
        var date: Date

        var isImage: Bool { imageFile != nil }
    }

    /// Pinned items first (most recently pinned on top), then the rest,
    /// newest first.
    @Published private(set) var items: [Item] = []

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?
    private var settings: SillSettings { .shared }
    private var imageCache: [String: NSImage] = [:]

    /// Unpinned items kept (pins don't count towards this).
    private let maxUnpinned = 20
    private let maxPinned = 20
    /// Bigger images than this are skipped (a full-screen screenshot as PNG
    /// is a few MB; this only excludes truly huge ones).
    private let maxImageBytes = 15 * 1024 * 1024

    private static let concealedTypes: [NSPasteboard.PasteboardType] = [
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
        NSPasteboard.PasteboardType("com.agilebits.onepassword"),
    ]

    init() {
        // Baseline against whatever's already on the pasteboard at launch,
        // so the first poll doesn't treat existing content as "new."
        lastChangeCount = pasteboard.changeCount
        if settings.clipboardRemember {
            load()
        } else {
            // Not remembering: start clean, including image files a
            // previous run left behind.
            removeAllStoredFiles()
        }
        // React to the Settings switch straight away.
        rememberObserver = settings.$clipboardRemember
            .dropFirst()
            .sink { [weak self] remember in
                // `$` publishes before the property changes, so pass the
                // new value along explicitly.
                if remember { self?.writeHistory() } else { self?.forgetSavedHistory() }
            }
    }

    private var rememberObserver: AnyCancellable?

    private func removeAllStoredFiles() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.storeDirectory,
                                                                    includingPropertiesForKeys: nil)) ?? []
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Capturing

    private func poll() {
        // `changeCount` increments on every pasteboard write — the cheap way
        // to detect "something changed" without reading the contents.
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        let types = pasteboard.types ?? []
        guard !types.contains(where: { Self.concealedTypes.contains($0) }) else { return }

        if let raw = pasteboard.string(forType: .string) {
            let string = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !string.isEmpty else { return }
            add(Item(id: UUID(), text: string, imageFile: nil, imageSize: nil, pinned: false, date: Date()))
        } else if settings.clipboardImages, let image = NSImage(pasteboard: pasteboard),
                  let png = Self.pngData(image), png.count <= maxImageBytes {
            let id = UUID()
            let file = id.uuidString + ".png"
            guard (try? png.write(to: Self.storeDirectory.appendingPathComponent(file))) != nil else { return }
            add(Item(id: id, text: nil, imageFile: file, imageSize: image.size, pinned: false, date: Date()))
        }
    }

    private func add(_ item: Item) {
        // Re-copying something already in the list moves it to the top
        // instead of adding a duplicate (pinned items stay pinned).
        if let text = item.text, let existing = items.firstIndex(where: { $0.text == text }) {
            var moved = items.remove(at: existing)
            moved.date = Date()
            items.insert(moved, at: moved.pinned ? 0 : pinnedCount)
            save()
            return
        }
        items.insert(item, at: pinnedCount)
        trim()
        save()
    }

    private var pinnedCount: Int { items.filter(\.pinned).count }

    private func trim() {
        let unpinned = items.filter { !$0.pinned }
        guard unpinned.count > maxUnpinned else { return }
        for old in unpinned.suffix(unpinned.count - maxUnpinned) {
            deleteFile(of: old)
            items.removeAll { $0.id == old.id }
        }
    }

    // MARK: - Actions (from the island)

    func copyBack(_ item: Item) {
        pasteboard.clearContents()
        if let text = item.text {
            pasteboard.setString(text, forType: .string)
        } else if let image = image(for: item) {
            pasteboard.writeObjects([image])
        }
        // Copying back changes changeCount too — bump the baseline so this
        // doesn't get re-captured as a "new" item on the next poll.
        lastChangeCount = pasteboard.changeCount
    }

    func togglePin(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var changed = items.remove(at: index)
        changed.pinned.toggle()
        if changed.pinned {
            guard pinnedCount < maxPinned else {
                // Pin limit reached: put it back exactly as it was.
                changed.pinned = false
                items.insert(changed, at: min(index, items.count))
                return
            }
            items.insert(changed, at: 0)
        } else {
            items.insert(changed, at: pinnedCount)
        }
        save()
    }

    func delete(_ item: Item) {
        deleteFile(of: item)
        items.removeAll { $0.id == item.id }
        save()
    }

    /// Clears everything that isn't pinned.
    func clearUnpinned() {
        for item in items where !item.pinned { deleteFile(of: item) }
        items.removeAll { !$0.pinned }
        save()
    }

    func image(for item: Item) -> NSImage? {
        guard let file = item.imageFile else { return nil }
        if let cached = imageCache[file] { return cached }
        let image = NSImage(contentsOf: Self.storeDirectory.appendingPathComponent(file))
        imageCache[file] = image
        return image
    }

    // MARK: - Saving

    /// ~/Library/Application Support/Sill Store/Clipboard — history.json plus one
    /// PNG per copied image.
    static let storeDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Sill Store/Clipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static var historyFile: URL { storeDirectory.appendingPathComponent("history.json") }

    private func save() {
        guard settings.clipboardRemember else { return }
        writeHistory()
    }

    private func writeHistory() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: Self.historyFile, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.historyFile),
              let saved = try? JSONDecoder().decode([Item].self, from: data) else { return }
        // Drop entries whose image file has gone missing.
        items = saved.filter { item in
            guard let file = item.imageFile else { return true }
            return FileManager.default.fileExists(atPath: Self.storeDirectory.appendingPathComponent(file).path)
        }
    }

    /// Called when "Remember after restart" is switched off: deletes the
    /// saved history file (the in-memory list stays until Sill quits).
    /// Image files are kept while their items are still in the list.
    func forgetSavedHistory() {
        try? FileManager.default.removeItem(at: Self.historyFile)
    }

    private func deleteFile(of item: Item) {
        guard let file = item.imageFile else { return }
        imageCache[file] = nil
        try? FileManager.default.removeItem(at: Self.storeDirectory.appendingPathComponent(file))
    }

    private static func pngData(_ image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
