import Foundation
import Combine

/// Watches `~/Downloads` for new files. Nowhere in macOS surfaces "you have
/// a new download" system-wide unless Finder happens to be open on that
/// folder — Safari's own download indicator only tracks Safari's own
/// downloads, not files placed there by anything else (Mail attachments,
/// AirDrop, a different browser, a script). Uses
/// `DispatchSource.makeFileSystemObjectSource` watching the folder's own
/// file descriptor for `.write` events — a standard, well-established GCD
/// API for lightweight single-directory watching, not the heavier
/// FSEvents framework meant for watching arbitrary filesystem-wide
/// changes. No special permission needed — reading the user's own
/// Downloads folder via plain `FileManager` needs nothing beyond what any
/// app already has.
final class DownloadsWatcher: ObservableObject {
    @Published private(set) var newestFile: URL?

    /// Fires once per genuinely new, complete file — never on the very
    /// first read at launch (existing files aren't "new"), and never for
    /// an in-progress browser download placeholder, only once it's been
    /// renamed to its real, final filename.
    var onNewFile: ((URL) -> Void)?

    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: CInt = -1
    private var knownFiles: Set<String> = []

    private var downloadsURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
    }

    func start() {
        knownFiles = currentFiles()

        fileDescriptor = open(downloadsURL.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor, eventMask: .write, queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.checkForNewFiles()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor, fd >= 0 {
                close(fd)
            }
        }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    private func currentFiles() -> Set<String> {
        (try? FileManager.default.contentsOfDirectory(atPath: downloadsURL.path)).map(Set.init) ?? []
    }

    private func checkForNewFiles() {
        let current = currentFiles()
        let added = current.subtracting(knownFiles)
        knownFiles = current

        // Ignore in-progress browser download placeholders (Safari's
        // `.download`, Chrome's `.crdownload`) — these get renamed to the
        // real filename once the download completes, which fires this
        // same check again with the real name. Showing the placeholder
        // too would mean announcing every download twice.
        guard let name = added.first(where: { !$0.hasSuffix(".download") && !$0.hasSuffix(".crdownload") })
        else { return }

        let url = downloadsURL.appendingPathComponent(name)
        newestFile = url
        onNewFile?(url)
    }
}
