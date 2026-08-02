import Foundation
import Testing
@testable import Macto

private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let suiteName = "MactoTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    try body(defaults)
}

@Test func preferenceDefaultsEnableBothFeatures() {
    withDefaults { defaults in
        let preferences = Preferences(defaults: defaults, preferredLanguages: ["zh-Hans-CN"])
        #expect(preferences.language == .simplifiedChinese)
        #expect(preferences.dockClickMinimizesActiveWindow)
        #expect(preferences.quitOnCloseEnabled)
        #expect(preferences.quitOnCloseApplications.isEmpty)
    }
}

@Test func preferencesPersist() {
    withDefaults { defaults in
        let preferences = Preferences(defaults: defaults)
        preferences.language = .english
        preferences.dockClickMinimizesActiveWindow = false
        preferences.quitOnCloseEnabled = false
        preferences.addQuitOnCloseApplication(
            bundleIdentifier: "com.example.editor",
            displayName: "Editor"
        )

        let restored = Preferences(defaults: defaults)
        #expect(restored.language == .english)
        #expect(!restored.dockClickMinimizesActiveWindow)
        #expect(!restored.quitOnCloseEnabled)
        #expect(restored.quitOnCloseApplications == [
            QuitOnCloseApplication(bundleIdentifier: "com.example.editor", displayName: "Editor")
        ])
    }
}

@Test func quitOnCloseApplicationsCanBeAddedDeduplicatedAndRemoved() {
    withDefaults { defaults in
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.addQuitOnCloseApplication(
            bundleIdentifier: "com.example.editor",
            displayName: "Editor"
        ))
        #expect(!preferences.addQuitOnCloseApplication(
            bundleIdentifier: "COM.EXAMPLE.EDITOR",
            displayName: "Duplicate"
        ))
        #expect(preferences.shouldQuitOnClose(bundleIdentifier: "COM.EXAMPLE.EDITOR"))

        preferences.quitOnCloseEnabled = false
        #expect(!preferences.shouldQuitOnClose(bundleIdentifier: "com.example.editor"))
        #expect(preferences.quitOnCloseApplications.count == 1)

        preferences.removeQuitOnCloseApplication(bundleIdentifier: "com.example.editor")
        #expect(preferences.quitOnCloseApplications.isEmpty)
    }
}

@Test func corruptStoredApplicationListFallsBackToEmpty() {
    withDefaults { defaults in
        defaults.set(Data("not-json".utf8), forKey: "quitOnCloseApplications")
        #expect(Preferences(defaults: defaults).quitOnCloseApplications.isEmpty)
    }
}

@Test func languageSelectionAndLocalizationAreComplete() {
    #expect(AppLanguage.systemDefault(preferredLanguages: ["zh-Hant-TW"]) == .simplifiedChinese)
    #expect(AppLanguage.systemDefault(preferredLanguages: ["en-US"]) == .english)
    #expect(AppLocalization.missingKeys(for: .simplifiedChinese).isEmpty)
    #expect(AppLocalization.missingKeys(for: .english).isEmpty)
}

@Test func windowTrackingRequiresAnEnabledNonemptyQuitList() {
    #expect(WindowTracker.shouldTrackWindows(
        quitOnCloseEnabled: true,
        hasQuitOnCloseApplications: true
    ))
    #expect(!WindowTracker.shouldTrackWindows(
        quitOnCloseEnabled: false,
        hasQuitOnCloseApplications: true
    ))
    #expect(!WindowTracker.shouldTrackWindows(
        quitOnCloseEnabled: true,
        hasQuitOnCloseApplications: false
    ))
}
