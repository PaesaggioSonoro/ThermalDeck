import AppKit
import UserNotifications
import ThermalCore

@MainActor
enum LocalAlerts {
    static func permission() async -> String {
        switch await authorizationStatus(from: .current()) {
        case UNAuthorizationStatus.authorized.rawValue, UNAuthorizationStatus.provisional.rawValue: "Allowed"
        case UNAuthorizationStatus.denied.rawValue: "Blocked in System Settings"
        case UNAuthorizationStatus.notDetermined.rawValue: "Permission required"
        default: "Permission unknown"
        }
    }

    private static func authorizationStatus(from center: UNUserNotificationCenter) async -> Int {
        // Older SDKs do not mark UNNotificationSettings as Sendable. Extract
        // the scalar inside the callback, without moving the settings object
        // across the main-actor boundary or weakening concurrency checking.
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus.rawValue)
            }
        }
    }

    static func request() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
        } catch {
            AppModel.log.error("Notification authorization failed")
        }
    }

    static func deliver(_ alert: MonitorAlert, detail: String) async {
        let center = UNUserNotificationCenter.current()
        let status = await authorizationStatus(from: center)
        guard status == UNAuthorizationStatus.authorized.rawValue ||
              status == UNAuthorizationStatus.provisional.rawValue else { return }
        let content = UNMutableNotificationContent()
        content.title = switch alert {
        case .highTemperature: "Temperature threshold reached"
        case .unavailable: "Thermal monitoring interrupted"
        case .fanControlStopped: "Fan override ended"
        case .fanControlDisconnected: "Fan control helper disconnected"
        case .fanRestoreUnconfirmed: "Automatic fan control unconfirmed"
        }
        content.body = detail
        do {
            try await center.add(UNNotificationRequest(identifier: "thermaldeck-\(alert)", content: content, trigger: nil))
        } catch {
            AppModel.log.error("Local notification delivery failed")
        }
    }
}
