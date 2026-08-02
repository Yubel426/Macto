import SwiftUI
import ApplicationServices
import AppKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @State private var accessibilityGranted = AXIsProcessTrusted()
    @State private var isShowingAppSelectionError = false

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 20) {
                header
                languageSelector
                Divider()
                dockClickSetting
                Divider()
                quitOnCloseSetting
                Divider()
                permissionStatus
            }
            .padding(24)
        }
        .frame(width: 480, height: 520)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            accessibilityGranted = AXIsProcessTrusted()
        }
        .alert(localized(.cannotAddApplication), isPresented: $isShowingAppSelectionError) {
            Button(localized(.ok), role: .cancel) {}
        } message: {
            Text(localized(.missingBundleIdentifier))
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "dock.rectangle")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.blue)
                .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("Macto").font(.title2.bold())
                Text(localized(.settingsSubtitle)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var languageSelector: some View {
        HStack(spacing: 12) {
            Text(localized(.languageLabel)).font(.headline)
            Spacer()
            Picker(localized(.languageLabel), selection: $preferences.language) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
    }

    private var dockClickSetting: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(localized(.dockClickMinimize), isOn: $preferences.dockClickMinimizesActiveWindow)
                .font(.headline)
            Text(localized(.dockClickMinimizeHelp))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var quitOnCloseSetting: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(localized(.quitOnCloseEnabled), isOn: $preferences.quitOnCloseEnabled)
                .font(.headline)
            Text(localized(.quitOnCloseHelp))
                .font(.callout)
                .foregroundStyle(.secondary)

            if preferences.quitOnCloseEnabled {
                HStack {
                    Text(localized(.quitOnCloseApplications)).font(.subheadline.weight(.semibold))
                    Spacer()
                    Button(action: chooseQuitOnCloseApplication) { Image(systemName: "plus") }
                        .buttonStyle(.borderless)
                        .help(localized(.addApplication))
                        .accessibilityLabel(localized(.addApplicationAccessibility))
                }

                if preferences.quitOnCloseApplications.isEmpty {
                    Text(localized(.noApplicationsAdded)).foregroundStyle(.secondary)
                } else {
                    ForEach(preferences.quitOnCloseApplications) { application in
                        HStack(spacing: 10) {
                            Image(nsImage: icon(for: application))
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(application.displayName).lineLimit(1)
                                Text(application.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Button {
                                preferences.removeQuitOnCloseApplication(
                                    bundleIdentifier: application.bundleIdentifier
                                )
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .help(localized(.removeApplication))
                            .accessibilityLabel(localized(
                                .removeApplicationAccessibility,
                                arguments: application.displayName
                            ))
                        }
                    }
                }
            }
        }
    }

    private var permissionStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accessibilityGranted ? Color.green : Color.orange)
                    .frame(width: 9, height: 9)
                Text(localized(accessibilityGranted ? .accessibilityGranted : .accessibilityRequired))
                    .foregroundStyle(.secondary)
                Spacer()
                if !accessibilityGranted {
                    Button(localized(.openAccessibilitySettings)) { requestAccessibility() }
                }
            }
            if !accessibilityGranted {
                Text(localized(.accessibilityInstructions))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func chooseQuitOnCloseApplication() {
        let panel = NSOpenPanel()
        panel.title = localized(.chooseQuitOnCloseApplication)
        panel.prompt = localized(.addPickerPrompt)
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true

        guard panel.runModal() == .OK else { return }
        var invalidSelection = false
        for url in panel.urls {
            guard let bundle = Bundle(url: url),
                  let bundleIdentifier = bundle.bundleIdentifier,
                  !bundleIdentifier.isEmpty else {
                invalidSelection = true
                continue
            }
            let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            _ = preferences.addQuitOnCloseApplication(
                bundleIdentifier: bundleIdentifier,
                displayName: displayName
            )
        }
        isShowingAppSelectionError = invalidSelection
    }

    private func icon(for application: QuitOnCloseApplication) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: application.bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "app", accessibilityDescription: application.displayName)
            ?? NSImage(size: NSSize(width: 28, height: 28))
    }

    private func localized(_ key: AppString, arguments: CVarArg...) -> String {
        AppLocalization.string(key, language: preferences.language, arguments: arguments)
    }
}
