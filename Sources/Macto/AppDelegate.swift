import AppKit
import SwiftUI
import Combine
import OSLog

final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum MenuTag {
        static let settings = 99
        static let dockClickEnabled = 100
        static let quit = 101
    }

    private let logger = Logger(subsystem: "app.macto.mac", category: "lifecycle")
    private let preferences = Preferences()
    private var tracker: WindowTracker?
    private var dockClickController: DockClickController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        tracker = WindowTracker(preferences: preferences)
        dockClickController = DockClickController(
            preferences: preferences,
            minimizeHandler: { [weak self] pid in
                self?.minimizeWindowFromDock(pid: pid) ?? false
            }
        )
        configureStatusItem()
        preferences.$language
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] language in self?.applyLanguage(language) }
            .store(in: &subscriptions)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "dock.rectangle",
            accessibilityDescription: "Macto"
        )

        let menu = NSMenu()
        menu.delegate = self
        let settings = menu.addItem(
            withTitle: localized(.menuSettings),
            action: #selector(showSettings),
            keyEquivalent: ","
        )
        settings.tag = MenuTag.settings
        settings.target = self

        let dockToggle = NSMenuItem(
            title: localized(.menuEnableDockClick),
            action: #selector(toggleDockClickEnabled(_:)),
            keyEquivalent: ""
        )
        dockToggle.tag = MenuTag.dockClickEnabled
        dockToggle.target = self
        menu.addItem(dockToggle)

        menu.addItem(.separator())
        let quit = menu.addItem(
            withTitle: localized(.menuQuit),
            action: #selector(terminate),
            keyEquivalent: "q"
        )
        quit.tag = MenuTag.quit
        quit.target = self
        item.menu = menu
        statusItem = item
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(preferences: preferences))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 520),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.contentViewController = controller
            window.title = localized(.settingsWindowTitle)
            window.isReleasedWhenClosed = false
            window.tabbingMode = .disallowed
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func toggleDockClickEnabled(_ sender: NSMenuItem) {
        preferences.dockClickMinimizesActiveWindow.toggle()
        sender.state = preferences.dockClickMinimizesActiveWindow ? .on : .off
    }

    @objc private func terminate() {
        NSApp.terminate(nil)
    }

    private func applyLanguage(_ language: AppLanguage) {
        statusItem?.menu?.item(withTag: MenuTag.settings)?.title = localized(.menuSettings, language: language)
        statusItem?.menu?.item(withTag: MenuTag.dockClickEnabled)?.title = localized(
            .menuEnableDockClick,
            language: language
        )
        statusItem?.menu?.item(withTag: MenuTag.quit)?.title = localized(.menuQuit, language: language)
        settingsWindow?.title = localized(.settingsWindowTitle, language: language)
    }

    private func localized(_ key: AppString, language: AppLanguage? = nil) -> String {
        AppLocalization.string(key, language: language ?? preferences.language)
    }

    private func minimizeWindowFromDock(pid: pid_t) -> Bool {
        if pid == ProcessInfo.processInfo.processIdentifier {
            guard let settingsWindow, settingsWindow.isVisible, !settingsWindow.isMiniaturized else { return false }
            settingsWindow.miniaturize(nil)
            return true
        }
        return tracker?.minimizeFocusedWindow(of: pid) ?? false
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        applyLanguage(preferences.language)
        menu.item(withTag: MenuTag.dockClickEnabled)?.state = preferences.dockClickMinimizesActiveWindow ? .on : .off
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === settingsWindow else { return }
        logger.notice("Settings window closed; returning to menu bar mode")
        NSApp.setActivationPolicy(.accessory)
    }
}
