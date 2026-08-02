import AppKit
import ApplicationServices
import Combine
import OSLog

private func accessibilityObserverCallback(
    _ observer: AXObserver,
    _ element: AXUIElement,
    _ notification: CFString,
    _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    let tracker = Unmanaged<WindowTracker>.fromOpaque(refcon).takeUnretainedValue()
    DispatchQueue.main.async {
        tracker.handleAccessibilityNotification(element: element, notification: notification as String)
    }
}

struct AXWindowKey: Hashable {
    let pid: pid_t
    let element: AXUIElement

    func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
        hasher.combine(CFHash(element))
    }

    static func == (lhs: AXWindowKey, rhs: AXWindowKey) -> Bool {
        lhs.pid == rhs.pid && CFEqual(lhs.element, rhs.element)
    }
}

private final class ObservedApplication {
    let pid: pid_t
    let observer: AXObserver
    var windowKeys = Set<AXWindowKey>()

    init(pid: pid_t, observer: AXObserver) {
        self.pid = pid
        self.observer = observer
    }

    deinit {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
}

final class WindowTracker {
    private let preferences: Preferences
    private let logger = Logger(subsystem: "app.macto.mac", category: "window-tracker")
    private var applications: [pid_t: ObservedApplication] = [:]
    private var quitOnCloseWindowKeys = Set<AXWindowKey>()
    private var subscriptions = Set<AnyCancellable>()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var refreshTimer: Timer?
    private var refreshScheduled = false

    init(preferences: Preferences) {
        self.preferences = preferences
        preferences.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshAll() }
            }
            .store(in: &subscriptions)

        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleRefresh()
            })
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshAll()
        }
        refreshAll()
    }

    deinit {
        refreshTimer?.invalidate()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach(center.removeObserver)
    }

    func refreshAll() {
        refreshScheduled = false
        guard Self.shouldTrackWindows(
            quitOnCloseEnabled: preferences.quitOnCloseEnabled,
            hasQuitOnCloseApplications: !preferences.quitOnCloseApplications.isEmpty
        ), AXIsProcessTrusted() else {
            quitOnCloseWindowKeys.removeAll()
            applications.removeAll()
            return
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let runningApps = NSWorkspace.shared.runningApplications.filter {
            !$0.isTerminated
                && $0.processIdentifier != ownPID
                && $0.activationPolicy == .regular
                && preferences.shouldQuitOnClose(bundleIdentifier: $0.bundleIdentifier)
        }
        let activePIDs = Set(runningApps.map(\.processIdentifier))
        var seenWindows = Set<AXWindowKey>()

        for application in runningApps {
            let pid = application.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(appElement, 1)
            ensureObservedApplication(pid: pid, element: appElement)
            let windows: [AXUIElement] = copyAttribute(kAXWindowsAttribute as CFString, from: appElement) ?? []
            for window in windows {
                let key = AXWindowKey(pid: pid, element: window)
                seenWindows.insert(key)
                if applications[pid]?.windowKeys.contains(key) != true {
                    registerDestroyedNotification(for: key)
                }
                let closeButton: AXUIElement? = copyAttribute(kAXCloseButtonAttribute as CFString, from: window)
                if closeButton != nil { quitOnCloseWindowKeys.insert(key) }
            }
        }

        let staleWindowKeys = applications.values.flatMap { application in
            application.windowKeys.filter { !seenWindows.contains($0) }
        }
        for key in staleWindowKeys {
            unregisterDestroyedNotification(for: key)
        }
        quitOnCloseWindowKeys.formIntersection(seenWindows)
        for pid in applications.keys where !activePIDs.contains(pid) {
            applications.removeValue(forKey: pid)
        }
    }

    fileprivate func handleAccessibilityNotification(element: AXUIElement, notification: String) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let key = AXWindowKey(pid: pid, element: element)

        if notification == kAXUIElementDestroyedNotification {
            let shouldQuit = quitOnCloseWindowKeys.remove(key) != nil
            applications[pid]?.windowKeys.remove(key)
            guard shouldQuit,
                  let application = NSRunningApplication(processIdentifier: pid),
                  preferences.shouldQuitOnClose(bundleIdentifier: application.bundleIdentifier),
                  !application.isTerminated else { return }
            logger.notice("Quitting pid=\(pid, privacy: .public) after its window closed")
            if !application.terminate() {
                logger.error("Unable to quit pid=\(pid, privacy: .public) after window close")
            }
        } else {
            scheduleRefresh()
        }
    }

    @discardableResult
    func minimizeFocusedWindow(of pid: pid_t) -> Bool {
        let application = AXUIElementCreateApplication(pid)
        let focusedWindow: AXUIElement? = copyAttribute(kAXFocusedWindowAttribute as CFString, from: application)
        let mainWindow: AXUIElement? = copyAttribute(kAXMainWindowAttribute as CFString, from: application)
        let windows: [AXUIElement] = copyAttribute(kAXWindowsAttribute as CFString, from: application) ?? []
        let candidates = uniqueElements([focusedWindow, mainWindow].compactMap { $0 } + windows)
        guard let window = candidates.first(where: { window in
            let minimized: Bool = copyAttribute(kAXMinimizedAttribute as CFString, from: window) ?? false
            return !minimized && canMinimize(window)
        }) else { return false }

        if let button: AXUIElement = copyAttribute(kAXMinimizeButtonAttribute as CFString, from: window),
           copyAttribute(kAXEnabledAttribute as CFString, from: button) ?? true {
            DispatchQueue.global(qos: .userInitiated).async {
                guard AXUIElementPerformAction(button, kAXPressAction as CFString) != .success else { return }
                _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            }
            return true
        }

        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(window, kAXMinimizedAttribute as CFString, &settable) == .success,
              settable.boolValue else { return false }
        DispatchQueue.global(qos: .userInitiated).async {
            _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        }
        return true
    }

    static func shouldTrackWindows(quitOnCloseEnabled: Bool, hasQuitOnCloseApplications: Bool) -> Bool {
        quitOnCloseEnabled && hasQuitOnCloseApplications
    }

    private func ensureObservedApplication(pid: pid_t, element: AXUIElement) {
        guard applications[pid] == nil else { return }
        var observerRef: AXObserver?
        guard AXObserverCreate(pid, accessibilityObserverCallback, &observerRef) == .success,
              let observer = observerRef else { return }
        let application = ObservedApplication(pid: pid, observer: observer)
        applications[pid] = application
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        _ = AXObserverAddNotification(
            observer,
            element,
            kAXWindowCreatedNotification as CFString,
            Unmanaged.passUnretained(self).toOpaque()
        )
    }

    private func registerDestroyedNotification(for key: AXWindowKey) {
        guard let application = applications[key.pid] else { return }
        let result = AXObserverAddNotification(
            application.observer,
            key.element,
            kAXUIElementDestroyedNotification as CFString,
            Unmanaged.passUnretained(self).toOpaque()
        )
        if result == .success || result == .notificationAlreadyRegistered {
            application.windowKeys.insert(key)
        }
    }

    private func unregisterDestroyedNotification(for key: AXWindowKey) {
        guard let application = applications[key.pid] else { return }
        _ = AXObserverRemoveNotification(
            application.observer,
            key.element,
            kAXUIElementDestroyedNotification as CFString
        )
        application.windowKeys.remove(key)
        quitOnCloseWindowKeys.remove(key)
    }

    private func canMinimize(_ window: AXUIElement) -> Bool {
        if let button: AXUIElement = copyAttribute(kAXMinimizeButtonAttribute as CFString, from: window),
           copyAttribute(kAXEnabledAttribute as CFString, from: button) ?? true {
            return true
        }
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(window, kAXMinimizedAttribute as CFString, &settable) == .success
            && settable.boolValue
    }

    private func uniqueElements(_ elements: [AXUIElement]) -> [AXUIElement] {
        var result: [AXUIElement] = []
        for element in elements where !result.contains(where: { CFEqual($0, element) }) {
            result.append(element)
        }
        return result
    }

    private func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in self?.refreshAll() }
    }

    private func copyAttribute<T>(_ attribute: CFString, from element: AXUIElement) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else { return nil }
        return value as? T
    }
}
