import AppKit

/// The words shown to the user, in their language. English is the key;
/// other languages live in Resources/<language>.lproj/Localizable.strings.
/// SwiftUI looks up plain literals such as Text("Clipboard") by itself, so
/// this is only for text put together in code.
func L(_ key: String, _ values: CVarArg...) -> String {
    let text = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    return values.isEmpty ? text : String(format: text, locale: .current, arguments: values)
}

enum Language: String, CaseIterable {
    case system = "", english = "en", turkish = "tr"

    /// Never translated: people look for their own language by its name.
    var name: String {
        switch self {
        case .system: return L("Same as my Mac")
        case .english: return "English"
        case .turkish: return "Türkçe"
        }
    }

    static var isTurkish: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true }

    private static let key = "sillSetting.language"

    /// macOS reads the language when an app starts, so a change shows after
    /// Sill has been reopened.
    static var chosen: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            if newValue == .system {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([newValue.rawValue], forKey: "AppleLanguages")
            }
        }
    }

    static func reopenSill() {
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        // The path is passed as an argument, never read as part of the command.
        helper.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? helper.run()
        NSApp.terminate(nil)
    }
}
