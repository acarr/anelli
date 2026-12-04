import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
final class LoginItem {
    private static let configuredKey = "launchAtLoginConfigured"

    private(set) var isEnabled: Bool
    private(set) var problem: String?

    init(defaults: UserDefaults) {
        isEnabled = Self.registersWithSystem ? SMAppService.mainApp.status == .enabled : false
        if !defaults.bool(forKey: Self.configuredKey) {
            defaults.set(true, forKey: Self.configuredKey)
            set(enabled: true)
        }
    }

    func set(enabled: Bool) {
        guard Self.registersWithSystem else {
            isEnabled = enabled
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    private static var registersWithSystem: Bool {
        #if DEBUG
        false
        #else
        true
        #endif
    }
}
