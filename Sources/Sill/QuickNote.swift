import Foundation
import Combine

/// A single persistent scratchpad note — deliberately simple: one note, no
/// history, no folders or tags. `UserDefaults`-backed so it survives a
/// relaunch, the same as custom timer presets.
final class QuickNote: ObservableObject {
    @Published var text: String {
        didSet { UserDefaults.standard.set(text, forKey: Self.defaultsKey) }
    }

    private static let defaultsKey = "sillQuickNote"

    init() {
        text = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? ""
    }
}
