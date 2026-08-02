import Foundation

struct QuitOnCloseApplication: Codable, Hashable, Identifiable {
    let bundleIdentifier: String
    let displayName: String

    var id: String { bundleIdentifier }
}

final class Preferences: ObservableObject {
    private enum Key {
        static let language = "appLanguage"
        static let dockClickMinimizesActiveWindow = "dockClickMinimizesActiveWindow"
        static let quitOnCloseEnabled = "quitOnCloseEnabled"
        static let quitOnCloseApplications = "quitOnCloseApplications"
    }

    private let defaults: UserDefaults

    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Key.language) }
    }

    @Published var dockClickMinimizesActiveWindow: Bool {
        didSet { defaults.set(dockClickMinimizesActiveWindow, forKey: Key.dockClickMinimizesActiveWindow) }
    }

    @Published var quitOnCloseEnabled: Bool {
        didSet { defaults.set(quitOnCloseEnabled, forKey: Key.quitOnCloseEnabled) }
    }

    @Published private(set) var quitOnCloseApplications: [QuitOnCloseApplication] {
        didSet {
            guard let data = try? JSONEncoder().encode(quitOnCloseApplications) else { return }
            defaults.set(data, forKey: Key.quitOnCloseApplications)
        }
    }

    init(
        defaults: UserDefaults = .standard,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) {
        self.defaults = defaults
        let systemLanguage = AppLanguage.systemDefault(preferredLanguages: preferredLanguages)
        let storedLanguageValue = defaults.object(forKey: Key.language) as? String
        let initialLanguage = storedLanguageValue.flatMap(AppLanguage.init(rawValue:)) ?? systemLanguage

        defaults.register(defaults: [
            Key.dockClickMinimizesActiveWindow: true,
            Key.quitOnCloseEnabled: true
        ])

        language = initialLanguage
        if storedLanguageValue != nil, AppLanguage(rawValue: storedLanguageValue ?? "") == nil {
            defaults.set(initialLanguage.rawValue, forKey: Key.language)
        }
        dockClickMinimizesActiveWindow = defaults.bool(forKey: Key.dockClickMinimizesActiveWindow)
        quitOnCloseEnabled = defaults.bool(forKey: Key.quitOnCloseEnabled)
        quitOnCloseApplications = Self.loadQuitOnCloseApplications(from: defaults)
    }

    @discardableResult
    func addQuitOnCloseApplication(bundleIdentifier: String, displayName: String) -> Bool {
        guard !bundleIdentifier.isEmpty,
              !quitOnCloseApplications.contains(where: {
                  $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame
              }) else { return false }
        quitOnCloseApplications.append(
            QuitOnCloseApplication(bundleIdentifier: bundleIdentifier, displayName: displayName)
        )
        return true
    }

    func removeQuitOnCloseApplication(bundleIdentifier: String) {
        quitOnCloseApplications.removeAll {
            $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame
        }
    }

    func shouldQuitOnClose(bundleIdentifier: String?) -> Bool {
        guard quitOnCloseEnabled, let bundleIdentifier else { return false }
        return quitOnCloseApplications.contains {
            $0.bundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame
        }
    }

    private static func loadQuitOnCloseApplications(from defaults: UserDefaults) -> [QuitOnCloseApplication] {
        guard let data = defaults.data(forKey: Key.quitOnCloseApplications),
              let applications = try? JSONDecoder().decode([QuitOnCloseApplication].self, from: data) else {
            return []
        }

        var seen = Set<String>()
        return applications.filter {
            let identifier = $0.bundleIdentifier.lowercased()
            return !identifier.isEmpty && seen.insert(identifier).inserted
        }
    }
}
