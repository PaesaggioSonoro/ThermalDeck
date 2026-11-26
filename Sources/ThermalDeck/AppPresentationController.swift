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
        if dashboard?.isMiniaturized == true { dashboard?.deminiaturize(nil) }
        openDashboard()
    }

    func bringOpenWindowForward() {
        let candidates = [dashboard].compactMap { $0 } + NSApp.windows
        guard let window = candidates.first(where: Self.isOpenAppWindow) else { return }
        Self.prepareForWindow()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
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
        let policy: NSApplication.ActivationPolicy = model.preferences.showIconInDock || hasOpenWindow ? .regular : .accessory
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
