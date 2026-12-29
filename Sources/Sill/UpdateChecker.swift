import AppKit
import Combine

/// Tells you when there's a newer Sill. About once a day it reads one small
/// file from Sill's website, which only holds the newest version number.
/// Nothing about you or your Mac is sent, and nothing is ever downloaded or
/// installed by itself.
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    /// The newer version, when there is one.
    @Published private(set) var available: String?

    static let updateURL = URL(string: "https://getsill.pages.dev/update")!
    private static let feedURL = URL(string: "https://getsill.pages.dev/latest.json")!
    private static let interval: TimeInterval = 24 * 60 * 60

    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private struct Feed: Decodable { let version: String }

    private var timer: Timer?
    private var lastSuccess: Date = .distantPast
    private var observer: AnyCancellable?
    // No cookies and nothing kept on disk.
    private lazy var session = URLSession(configuration: .ephemeral)

    func start() {
        guard timer == nil else { return }
        // Hourly look at the clock rather than one 24-hour timer, which
        // would never finish on a Mac that sleeps a lot. A failed check
        // (offline, say) is tried again an hour later.
        let t = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.checkIfDue() }
        t.tolerance = 5 * 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // (`$` publishes before the value is stored, so act a moment later.)
        observer = SillSettings.shared.$checkForUpdates.dropFirst().sink { [weak self] on in
            DispatchQueue.main.async {
                if on { self?.checkIfDue() } else { self?.available = nil; self?.lastSuccess = .distantPast }
            }
        }
        checkIfDue()
    }

    private func checkIfDue() {
        guard SillSettings.shared.checkForUpdates, Date().timeIntervalSince(lastSuccess) >= Self.interval else { return }
        var request = URLRequest(url: Self.feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Sill", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { [weak self] data, response, _ in
            let newest = (response as? HTTPURLResponse)?.statusCode == 200 ? data.flatMap(Self.version(in:)) : nil
            DispatchQueue.main.async {
                guard let self, let newest, SillSettings.shared.checkForUpdates else { return }
                self.lastSuccess = Date()
                self.available = Self.isNewer(newest, than: Self.installedVersion) ? newest : nil
                Log.debug("newest version \(newest), installed \(Self.installedVersion)")
            }
        }.resume()
    }

    /// Only a plain number like 1.3 or 1.3.1 is accepted.
    static func version(in data: Data) -> String? {
        guard data.count < 4096, let feed = try? JSONDecoder().decode(Feed.self, from: data),
              parts(feed.version) != nil else { return nil }
        return feed.version
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        guard let x = parts(a), let y = parts(b) else { return false }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    private static func parts(_ version: String) -> [Int]? {
        let pieces = version.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = pieces.compactMap { piece in
            (1...4).contains(piece.count) && piece.allSatisfy { $0.isASCII && $0.isNumber } ? Int(piece) : nil
        }
        return (1...4).contains(pieces.count) && numbers.count == pieces.count ? numbers : nil
    }

    #if SILLTEST
    func pretend(_ version: String?) { available = version }
    #endif
}
