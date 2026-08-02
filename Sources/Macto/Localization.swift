import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    static func systemDefault(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard let preferredLanguage = preferredLanguages.first?.lowercased() else { return .english }
        return preferredLanguage.hasPrefix("zh") ? .simplifiedChinese : .english
    }
}

enum AppString: String, CaseIterable {
    case settingsWindowTitle = "settings.window.title"
    case settingsSubtitle = "settings.subtitle"
    case languageLabel = "language.label"
    case dockClickMinimize = "dock_click.title"
    case dockClickMinimizeHelp = "dock_click.help"
    case quitOnCloseEnabled = "quit_on_close.enabled"
    case quitOnCloseHelp = "quit_on_close.help"
    case quitOnCloseApplications = "quit_on_close.title"
    case addApplication = "quit_on_close.add"
    case addApplicationAccessibility = "quit_on_close.add.accessibility"
    case noApplicationsAdded = "quit_on_close.empty"
    case removeApplication = "quit_on_close.remove"
    case removeApplicationAccessibility = "quit_on_close.remove.accessibility"
    case accessibilityGranted = "accessibility.granted"
    case accessibilityRequired = "accessibility.required"
    case openAccessibilitySettings = "accessibility.open_settings"
    case accessibilityInstructions = "accessibility.instructions"
    case chooseQuitOnCloseApplication = "quit_on_close.picker.title"
    case addPickerPrompt = "quit_on_close.picker.prompt"
    case cannotAddApplication = "quit_on_close.error.title"
    case missingBundleIdentifier = "quit_on_close.error.missing_bundle_identifier"
    case ok = "common.ok"
    case menuSettings = "menu.settings"
    case menuEnableDockClick = "menu.enable_dock_click"
    case menuQuit = "menu.quit"
}

enum AppLocalization {
    static func string(
        _ key: AppString,
        language: AppLanguage,
        arguments: [CVarArg] = []
    ) -> String {
        let format = table(for: language)[key.rawValue] ?? key.rawValue
        guard !arguments.isEmpty else { return format }
        return String(format: format, locale: language.locale, arguments: arguments)
    }

    static func missingKeys(for language: AppLanguage) -> [AppString] {
        AppString.allCases.filter { string($0, language: language) == $0.rawValue }
    }

    private static let tables: [AppLanguage: [String: String]] = Dictionary(
        uniqueKeysWithValues: AppLanguage.allCases.map { ($0, loadTable(for: $0)) }
    )

    private static func table(for language: AppLanguage) -> [String: String] {
        tables[language] ?? [:]
    }

    private static func loadTable(for language: AppLanguage) -> [String: String] {
        guard let url = packagedLocalizationURL(for: language) ?? Bundle.module.url(
            forResource: "Localizable",
            withExtension: "strings",
            subdirectory: nil,
            localization: language.rawValue
        ),
        let dictionary = NSDictionary(contentsOf: url) as? [String: String] else {
            return [:]
        }
        return dictionary
    }

    private static func packagedLocalizationURL(for language: AppLanguage) -> URL? {
        guard let resourcesURL = Bundle.main.resourceURL else { return nil }
        let url = resourcesURL
            .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
            .appendingPathComponent("Localizable.strings")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
