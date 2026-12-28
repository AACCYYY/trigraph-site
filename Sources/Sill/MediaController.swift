import AppKit
import CoreImage
import Combine

struct NowPlaying: Equatable {
    var app: String          // "Spotify" | "Music"
    var title: String
    var artist: String
    var artworkURL: String
    var position: Double
    var duration: Double
    var isPlaying: Bool
}

/// Reads Now Playing state by talking to Spotify / Music over Apple Events.
///
/// Why not MediaRemote: since macOS 15.4 the `mediaremoted` daemon checks for an
/// entitlement no third-party app can obtain, so `MRMediaRemoteGetNowPlayingInfo`
/// returns nothing. The workarounds either disable SIP or proxy through
/// /usr/bin/perl (entitled by virtue of its com.apple.* bundle id). Apple Events
/// are duller and they keep working across OS updates.
// Compiled under whatever Swift language mode the host toolchain defaults to
// for a 5.9 tools-version manifest (Swift 5 mode on all current toolchains,
// including Swift 6.0.3). If a future toolchain defaults this to Swift 6 mode,
// the background AppleScript polling below (writing to @Published state from
// a background queue via DispatchQueue.main.async) will need @MainActor
// annotations audited — Swift 6's strict concurrency checking treats that
// pattern as an error, not a warning.
final class MediaController: ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying?
    @Published private(set) var artwork: NSImage?
    /// A rough average colour of the current artwork, computed once when it
    /// loads rather than on every redraw — used to tint the media page's
    /// background, iOS-lock-screen style. nil whenever `artwork` is nil.
    @Published private(set) var artworkAverageColor: NSColor?

    /// When `nowPlaying.position` was sampled, so the scrubber can interpolate
    /// between polls instead of stepping every 2 seconds.
    private(set) var updatedAt: Date = .distantPast
    /// Surfaced in diagnostics: distinguishes "nothing playing" from "permission denied".
    private(set) var lastError: String?

    private var timer: Timer?
    private let queue = DispatchQueue(label: "sill.media", qos: .utility)
    private var loadedArtworkURL: String?
    private var artworkTask: URLSessionDataTask?

    private static let bundleIDs = [
        "Spotify": "com.spotify.client",
        "Music": "com.apple.Music"
    ]

    /// Battery: asking Spotify/Music what's playing launches a script each
    /// time, so it isn't done every 2 seconds around the clock any more.
    /// Fast (2 s) only while the island is open and you can see it; slow
    /// (30 s) the rest of the time. On top of that, Spotify and Music both
    /// broadcast a system-wide notice whenever the track or play/pause state
    /// changes, and each one triggers an immediate refresh — so changes
    /// still show up straight away.
    private var fastPolling = false
    private let changeListener = PlayerChangeListener()

    func start() {
        poll()
        scheduleTimer()
        changeListener.onChange = { [weak self] in
            // The player posts before its scripting state has fully updated.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.poll() }
        }
        changeListener.start()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        changeListener.stop()
    }

    /// Called by the controller when the island opens/closes.
    func setFastPolling(_ fast: Bool) {
        guard fast != fastPolling else { return }
        fastPolling = fast
        guard timer != nil else { return }
        if fast { poll() }
        scheduleTimer()
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: fastPolling ? 2.0 : 30.0, repeats: true) { [weak self] _ in self?.poll() }
        t.tolerance = fastPolling ? 0.2 : 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - Transport

    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    /// Seeks to an absolute position in seconds. `player position` is read
    /// identically for both Spotify and Music elsewhere in this file (see
    /// `query`), with no per-app difference — writing it back works the
    /// same way, so this needs no app-specific branching either.
    func seek(to position: Double) {
        guard let app = nowPlaying?.app ?? runningPlayer() else { return }
        let clamped = max(0, position)
        let script = "tell application \"\(app)\" to set player position to \(clamped)"
        queue.async { _ = Self.runOSA(script) }

        // Optimistic UI: jump the displayed position immediately rather than
        // waiting up to 2 seconds for the next poll — same reasoning as
        // playPause()'s optimistic isPlaying flip below.
        if var np = nowPlaying {
            np.position = clamped
            nowPlaying = np
            updatedAt = Date()
        }
    }

    private func send(_ command: String) {
        guard let app = nowPlaying?.app ?? runningPlayer() else { return }
        let script = "tell application \"\(app)\" to \(command)"
        queue.async { _ = Self.runOSA(script) }

        // Optimistic UI: flip the play state now, the next poll corrects it.
        if command == "playpause", var np = nowPlaying {
            np.isPlaying.toggle()
            nowPlaying = np
            updatedAt = Date()
        }
    }

    private func runningPlayer() -> String? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for name in ["Spotify", "Music"] {
            if let id = Self.bundleIDs[name], running.contains(id) { return name }
        }
        return nil
    }

    // MARK: - Polling

    private func poll() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let candidates = ["Spotify", "Music"].filter { name in
            guard let id = Self.bundleIDs[name] else { return false }
            return running.contains(id)
        }

        guard !candidates.isEmpty else {
            if nowPlaying != nil || artwork != nil {
                nowPlaying = nil
                artwork = nil
                artworkAverageColor = nil
                loadedArtworkURL = nil
            }
            lastError = nil
            return
        }

        queue.async { [weak self] in
            guard let self else { return }
            var found: NowPlaying?
            var error: String?
            // Labelled, because a bare `break` inside a switch exits the switch,
            // not the loop — which would let a paused Music silently override a
            // playing Spotify.
            search: for app in candidates {
                switch Self.query(app: app) {
                case .success(let np):
                    if let np {
                        found = np
                        if np.isPlaying { break search }   // a playing app wins
                    }
                case .failure(let message):
                    error = "\(app): \(message)"
                }
            }
            let snapshot = found
            let snapshotError = error
            DispatchQueue.main.async {
                self.updatedAt = Date()
                self.lastError = snapshotError
                self.nowPlaying = snapshot
                self.refreshArtwork(for: snapshot)
                if let snapshotError { Log.debug(snapshotError) }
            }
        }
    }

    private enum QueryResult {
        case success(NowPlaying?)    // nil = running but stopped
        case failure(String)
    }

    private static func query(app: String) -> QueryResult {
        let artworkLine = app == "Spotify"
            ? "set sillArt to (artwork url of current track)"
            : "set sillArt to \"\""
        // Spotify reports duration in milliseconds, Music in seconds.
        let durationExpr = app == "Spotify"
            ? "((duration of current track) / 1000)"
            : "(duration of current track)"

        // Verbose variable names on purpose: AppleScript resolves bare
        // identifiers against the target app's dictionary first, so a short name
        // like `art` or `a` can collide with terminology and fail obscurely.
        // The try block separates "no track loaded" from "permission denied" —
        // a denial fails osascript itself, before this body ever runs.
        let script = """
        tell application "\(app)"
            try
                set sillState to (player state as text)
                if sillState is "stopped" then return "STOPPED"
                set sillTitle to (name of current track)
                set sillArtist to (artist of current track)
                \(artworkLine)
                set sillPos to (player position)
                set sillDur to \(durationExpr)
                return sillState & "\\t" & sillTitle & "\\t" & sillArtist & "\\t" & (sillArt as text) & "\\t" & (sillPos as text) & "\\t" & (sillDur as text)
            on error errorMessage
                return "SILLERROR\\t" & errorMessage
            end try
        end tell
        """

        guard let raw = runOSA(script) else {
            // Almost always a denied or unanswered Apple Events prompt.
            return .failure("script failed (check Privacy > Automation)")
        }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "STOPPED" || trimmed.isEmpty { return .success(nil) }
        if trimmed.hasPrefix("SILLERROR") {
            let detail = trimmed.components(separatedBy: "\t").dropFirst().joined(separator: " ")
            // No track loaded is the common, boring case — not worth surfacing.
            return detail.isEmpty ? .success(nil) : .failure(detail)
        }

        let parts = trimmed.components(separatedBy: "\t")
        guard parts.count >= 6 else { return .failure("unexpected reply: \(trimmed.prefix(60))") }

        // Spotify hands back "missing value" for local files with no cover art.
        var art = parts[3]
        if art == "missing value" || !art.lowercased().hasPrefix("http") { art = "" }

        return .success(NowPlaying(
            app: app,
            title: parts[1],
            artist: parts[2],
            artworkURL: art,
            position: number(parts[4]),
            duration: number(parts[5]),
            isPlaying: parts[0].lowercased().contains("playing")
        ))
    }

    /// AppleScript formats reals with the *user's* decimal separator, so a Dutch
    /// or German system returns "12,345" and a naive Double() init returns nil.
    private static func number(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    /// Runs through /usr/bin/osascript in a child process rather than
    /// NSAppleScript in-process: NSAppleScript is not thread-safe, and a hung
    /// player would otherwise block whichever thread called it.
    private static func runOSA(_ source: String) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", source]
        let out = Pipe()
        proc.standardOutput = out
        // Discarding stderr rather than piping it: with two pipes, blocking on
        // stdout while stderr fills its 64K buffer is a classic deadlock.
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Artwork

    private func refreshArtwork(for playing: NowPlaying?) {
        let url = playing?.artworkURL ?? ""

        guard !url.isEmpty, let parsed = URL(string: url) else {
            // Covers Music (no artwork URL in its dictionary) and stopped state.
            if artwork != nil { artwork = nil }
            if artworkAverageColor != nil { artworkAverageColor = nil }
            loadedArtworkURL = nil
            return
        }
        guard url != loadedArtworkURL else { return }

        loadedArtworkURL = url
        artworkTask?.cancel()
        artworkTask = URLSession.shared.dataTask(with: parsed) { [weak self] data, _, _ in
            guard let data, let image = NSImage(data: data) else { return }
            // Computed here, off the main thread — URLSession's completion
            // handler already runs on a background queue, and CIAreaAverage
            // is real CPU work, not something to do on every redraw or block
            // the main thread with.
            let averageColor = Self.averageColor(of: image)
            DispatchQueue.main.async {
                // Guard against a slow response for a track you've already skipped.
                guard self?.loadedArtworkURL == url else { return }
                self?.artwork = image
                self?.artworkAverageColor = averageColor
            }
        }
        artworkTask?.resume()
    }

    /// Rough average colour via Core Image's `CIAreaAverage` filter — this
    /// exact pattern (average filter → render to a 1x1 bitmap → read the
    /// four bytes back) is the standard, widely-used idiom for this; nothing
    /// exotic, verified against several independent working implementations
    /// before writing it here rather than guessed at.
    private static func averageColor(of image: NSImage) -> NSColor? {
        guard let tiff = image.tiffRepresentation, let ciImage = CIImage(data: tiff) else { return nil }

        let extent = ciImage.extent
        let extentVector = CIVector(x: extent.origin.x, y: extent.origin.y,
                                    z: extent.size.width, w: extent.size.height)
        guard let filter = CIFilter(name: "CIAreaAverage",
                                    parameters: [kCIInputImageKey: ciImage, kCIInputExtentKey: extentVector]),
              let outputImage = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        // kCFNull, specifically — not NSNull() — disables color management
        // for this render, which is what every working example of this
        // pattern uses and what makes the raw bytes come back as plain sRGB.
        let context = CIContext(options: [.workingColorSpace: kCFNull as Any])
        context.render(outputImage, toBitmap: &bitmap, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)

        return NSColor(red: CGFloat(bitmap[0]) / 255,
                       green: CGFloat(bitmap[1]) / 255,
                       blue: CGFloat(bitmap[2]) / 255,
                       alpha: 1)
    }
}

/// Listens for the "playback changed" broadcasts Spotify and Music send.
/// Uses the selector-based API with `.deliverImmediately`: AppKit otherwise
/// holds back these system-wide notices while an app is in the background,
/// and Sill is always in the background.
final class PlayerChangeListener: NSObject {
    var onChange: (() -> Void)?
    private var listening = false
    private static let names = [
        "com.spotify.client.PlaybackStateChanged",
        "com.apple.Music.playerInfo",
    ]

    func start() {
        guard !listening else { return }
        listening = true
        for name in Self.names {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(changed(_:)), name: Notification.Name(name),
                object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    func stop() {
        guard listening else { return }
        listening = false
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func changed(_ note: Notification) {
        onChange?()
    }
}
