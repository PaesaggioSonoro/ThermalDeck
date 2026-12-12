import AppKit
import Combine
import Observation
import OSLog

/// Keeps Dock presence separate from foreground activity and monitoring cadence.
@MainActor
final class AppPresentationController {
    weak var dashboard: NSWindow?
    private let model: AppModel
    private let openDashboard: () -> Void
    private let foreground = WindowForegroundRequest()
    private weak var foregroundWindow: NSWindow?
    private var windowObservers: [AnyCancellable] = []
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "org.thermaldeck.local", category: "presentation")

    init(model: AppModel, dashboard: NSWindow?, openDashboard: @escaping () -> Void) {
        self.model = model
        self.dashboard = dashboard
        self.openDashboard = openDashboard
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
                     NSWindow.willCloseNotification] {
            windowObservers.append(NotificationCenter.default.publisher(for: name).sink { [weak self] note in
                MainActor.assumeIsolated {
                    if name == NSWindow.willCloseNotification, let window = note.object as? NSWindow,
                       window === self?.foregroundWindow {
                        self?.foreground.cancel()
                        self?.foregroundWindow = nil
                    }
                    self?.updateDockVisibility(excluding: name == NSWindow.willCloseNotification ? note.object as? NSWindow : nil)
                }
            })
        }
        observeDockPreference()
    }

    static func prepareForWindow() {
        setPolicy(.regular)
    }

    func showDashboard() {
        Self.prepareForWindow()
        openDashboard()
        requestForeground { [weak self] in self?.dashboard }
    }

    func bringOpenWindowForward() {
        let candidates = [dashboard].compactMap { $0 } + NSApp.windows
        guard let window = candidates.first(where: Self.isOpenAppWindow) else { return }
        Self.prepareForWindow()
        requestForeground { [weak window] in window }
    }

    private func requestForeground(window: @escaping @MainActor () -> NSWindow?) {
        foregroundWindow = window().flatMap { Self.isOpenAppWindow($0) ? $0 : nil }
        foreground.start { [weak self] in
            guard let self else { return false }
            // Dock policy changes, SwiftUI window creation and app activation finish on
            // different run-loop turns. Establish the activation target before requesting focus.
            Self.prepareForWindow()
            NSApp.unhide(nil)
            guard let window = window(), window.isVisible || window.isMiniaturized else { return false }
            self.foregroundWindow = window
            if window.isMiniaturized { window.deminiaturize(nil) }
            if window.canBecomeMain { window.makeMain() }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            // A direct Show command must also reveal the window while activation settles.
            window.orderFrontRegardless()
            let focused = NSApp.isActive && window.isVisible && window.isKeyWindow
            if focused { Self.log.info("Window foreground confirmed") }
            return focused
        } completion: { [weak self] focused in
            if !focused {
                Self.log.error("Window activation not confirmed: active=\(NSApp.isActive, privacy: .public), key=\(self?.foregroundWindow?.isKeyWindow ?? false, privacy: .public), visible=\(self?.foregroundWindow?.isVisible ?? false, privacy: .public)")
            }
            self?.foregroundWindow = nil
            self?.updateDockVisibility()
        }
    }

    private func observeDockPreference() {
        _ = withObservationTracking {
            model.preferences.showIconInDock
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeDockPreference() }
        }
        updateDockVisibility()
    }

    private func updateDockVisibility(excluding closingWindow: NSWindow? = nil) {
        // Occluded windows still count as open. Minimized windows keep their Dock entry.
        let hasOpenWindow = NSApp.windows.contains {
            $0 !== closingWindow && Self.isOpenAppWindow($0)
        }
        let policy: NSApplication.ActivationPolicy = model.preferences.showIconInDock || hasOpenWindow || foreground.isPending ? .regular : .accessory
        Self.setPolicy(policy)
    }

    private static func isOpenAppWindow(_ window: NSWindow) -> Bool {
        window.styleMask.contains(.titled) && (window.isVisible || window.isMiniaturized)
    }

    private static func setPolicy(_ policy: NSApplication.ActivationPolicy) {
        guard NSApp.activationPolicy() != policy else { return }
        if NSApp.setActivationPolicy(policy) {
            log.info("Dock icon: \(policy == .regular ? "shown" : "hidden", privacy: .public)")
        } else {
            log.error("Could not update Dock visibility")
        }
    }
}
