import AppKit
import UserNotifications

@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var menuBar: MenuBarStatusController?
    private var presentation: AppPresentationController?
    private weak var dashboardWindow: NSWindow?
    private weak var model: AppModel?
    private var restoringForQuit = false

    func trackDashboard(_ window: NSWindow) {
        dashboardWindow = window
        presentation?.dashboard = window
        AppPresentationController.prepareForWindow()
    }

    func showDashboard() { presentation?.showDashboard() }

    func installMenuBar(model: AppModel, showDashboard: @escaping () -> Void) {
        guard menuBar == nil else { return }
        self.model = model
        let presentation = AppPresentationController(model: model, dashboard: dashboardWindow, openDashboard: showDashboard)
        self.presentation = presentation
        menuBar = MenuBarStatusController(model: model, showDashboard: presentation.showDashboard,
                                          bringOpenWindowForward: presentation.bringOpenWindowForward)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Monitoring and fan control belong to the app, not the dashboard window.
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model?.restoreAutomaticCooling()
        guard let cooling = model?.liveCooling, cooling.needsRestoration else { return .terminateNow }
        guard !restoringForQuit else { return .terminateLater }
        restoringForQuit = true
        Task {
            let restored = await cooling.restore()
            restoringForQuit = false
            sender.reply(toApplicationShouldTerminate: restored)
            if !restored {
                NSApp.activate()
                let alert = NSAlert()
                alert.messageText = "Automatic fan control could not be confirmed."
                alert.informativeText = "ThermalDeck is still open. Choose Restore Automatic in Overview to retry."
                alert.runModal()
            }
        }
        return .terminateLater
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
