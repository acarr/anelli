import AnelliCore
import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    enum Key {
        static let iconStyle = "iconStyle"
        static let percentVisibility = "percentVisibility"
        static let percentMode = "percentMode"
        static let meterSource = "meterSource"
        static let warnAt = "warnAt"
        static let orangeNearLimit = "orangeNearLimit"
        static let showName = "showName"
        static let refreshInterval = "refreshInterval"
        static let notifyNearLimit = "notifyNearLimit"
        static let notifySwitch = "notifySwitch"
        static let notifyReset = "notifyReset"
        static let cswapPath = "cswapPath"
        static let autoSwitch = "autoSwitch"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var iconStyle: IconStyle {
        didSet { defaults.set(iconStyle.rawValue, forKey: Key.iconStyle) }
    }

    var percentVisibility: PercentVisibility {
        didSet { defaults.set(percentVisibility.rawValue, forKey: Key.percentVisibility) }
    }

    var percentMode: PercentMode {
        didSet { defaults.set(percentMode.rawValue, forKey: Key.percentMode) }
    }

    var meterSource: MeterSource {
        didSet { defaults.set(meterSource.rawValue, forKey: Key.meterSource) }
    }

    var warnAt: Int {
        didSet { defaults.set(warnAt, forKey: Key.warnAt) }
    }

    var orangeNearLimit: Bool {
        didSet { defaults.set(orangeNearLimit, forKey: Key.orangeNearLimit) }
    }

    var showName: Bool {
        didSet { defaults.set(showName, forKey: Key.showName) }
    }

    var refreshInterval: RefreshInterval {
        didSet { defaults.set(refreshInterval.rawValue, forKey: Key.refreshInterval) }
    }

    var notifyNearLimit: Bool {
        didSet { defaults.set(notifyNearLimit, forKey: Key.notifyNearLimit) }
    }

    var notifySwitch: Bool {
        didSet { defaults.set(notifySwitch, forKey: Key.notifySwitch) }
    }

    var notifyReset: Bool {
        didSet { defaults.set(notifyReset, forKey: Key.notifyReset) }
    }

    var cswapPath: String {
        didSet { defaults.set(cswapPath, forKey: Key.cswapPath) }
    }

    var autoSwitch: Bool {
        didSet { defaults.set(autoSwitch, forKey: Key.autoSwitch) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        iconStyle = defaults.string(forKey: Key.iconStyle).flatMap(IconStyle.init(rawValue:)) ?? .ring
        percentVisibility = defaults.string(forKey: Key.percentVisibility).flatMap(PercentVisibility.init(rawValue:)) ?? .nearLimit
        percentMode = defaults.string(forKey: Key.percentMode).flatMap(PercentMode.init(rawValue:)) ?? .used
        meterSource = defaults.string(forKey: Key.meterSource).flatMap(MeterSource.init(rawValue:)) ?? .closest
        warnAt = Self.number(defaults, Key.warnAt).flatMap { WarningThreshold.choices.contains($0) ? $0 : nil }
            ?? WarningThreshold.standard
        orangeNearLimit = Self.flag(defaults, Key.orangeNearLimit, otherwise: true)
        showName = Self.flag(defaults, Key.showName, otherwise: false)
        refreshInterval = Self.number(defaults, Key.refreshInterval).flatMap(RefreshInterval.init(rawValue:)) ?? .twoMinutes
        notifyNearLimit = Self.flag(defaults, Key.notifyNearLimit, otherwise: true)
        notifySwitch = Self.flag(defaults, Key.notifySwitch, otherwise: true)
        notifyReset = Self.flag(defaults, Key.notifyReset, otherwise: false)
        cswapPath = defaults.string(forKey: Key.cswapPath) ?? ""
        autoSwitch = Self.flag(defaults, Key.autoSwitch, otherwise: true)
    }

    var meterOptions: MeterOptions {
        MeterOptions(
            style: iconStyle,
            visibility: percentVisibility,
            mode: percentMode,
            source: meterSource,
            warnAt: warnAt,
            orangeNearLimit: orangeNearLimit,
            showName: showName
        )
    }

    var rowStyle: RowStyle {
        RowStyle(warnAt: warnAt, orangeNearLimit: orangeNearLimit)
    }

    private static func flag(_ defaults: UserDefaults, _ key: String, otherwise standard: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? standard : defaults.bool(forKey: key)
    }

    private static func number(_ defaults: UserDefaults, _ key: String) -> Int? {
        defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key)
    }
}
