import AnelliCore
import AppKit

struct LaunchOptions {
    static let demoSuite = "dev.oddly.anelli.demo"

    var demo: DemoCSwap.Scenario?
    var appearance: NSAppearance.Name?
    var opensMenu = false
    var settingsTab: String?
    var opensSetup = false
    var snapshotPath: String?

    init(arguments: UserDefaults = .standard) {
        #if DEBUG
        demo = arguments.string(forKey: "AnelliDemo").flatMap(DemoCSwap.Scenario.init(rawValue:))
        appearance = switch arguments.string(forKey: "AnelliAppearance") {
        case "dark": .darkAqua
        case "light": .aqua
        default: nil
        }
        opensMenu = arguments.bool(forKey: "AnelliOpenMenu")
        settingsTab = arguments.string(forKey: "AnelliOpenSettings")
        opensSetup = arguments.bool(forKey: "AnelliOpenSetup")
        snapshotPath = arguments.string(forKey: "AnelliSnapshot")
        #endif
    }

    func settingsDefaults() -> UserDefaults {
        guard demo != nil, let demoDefaults = UserDefaults(suiteName: Self.demoSuite) else { return .standard }
        demoDefaults.removePersistentDomain(forName: Self.demoSuite)
        return demoDefaults
    }

    @MainActor
    func source(customPath: @escaping @MainActor () -> String) -> CSwapSource {
        guard let demo else { return CSwapSource(mode: .installed(customPath: customPath)) }
        return CSwapSource(mode: .fixed(DemoCSwap(scenario: demo)))
    }
}
