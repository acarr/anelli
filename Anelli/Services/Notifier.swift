import AnelliCore
import Foundation
import UserNotifications

@MainActor
final class Notifier {
    private enum Permission {
        case unknown
        case allowed
        case refused
    }

    private let isEnabled: Bool
    private var permission = Permission.unknown

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }

    func post(_ alerts: [UsageAlert]) {
        guard isEnabled, !alerts.isEmpty else { return }
        Task {
            guard await allowed() else { return }
            for alert in alerts {
                let content = UNMutableNotificationContent()
                content.title = alert.title
                content.body = alert.body
                try? await UNUserNotificationCenter.current().add(
                    UNNotificationRequest(identifier: alert.identifier, content: content, trigger: nil)
                )
            }
        }
    }

    private func allowed() async -> Bool {
        if permission == .unknown {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            permission = granted ? .allowed : .refused
        }
        return permission == .allowed
    }
}
