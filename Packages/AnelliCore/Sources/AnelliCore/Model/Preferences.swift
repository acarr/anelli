import Foundation

public enum IconStyle: String, CaseIterable, Sendable {
    case ring
    case bar
    case twoBars
    case pie
    case numberOnly

    public var title: String {
        switch self {
        case .ring: "Ring"
        case .bar: "Bar"
        case .twoBars: "Two Bars"
        case .pie: "Pie"
        case .numberOnly: "Number Only"
        }
    }
}

public enum PercentVisibility: String, CaseIterable, Sendable {
    case always
    case nearLimit
    case never

    public var title: String {
        switch self {
        case .always: "Always"
        case .nearLimit: "Near Limit"
        case .never: "Never"
        }
    }
}

public enum PercentMode: String, CaseIterable, Sendable {
    case used
    case remaining

    public var title: String {
        switch self {
        case .used: "Used"
        case .remaining: "Remaining"
        }
    }

    public var help: String {
        switch self {
        case .used: "The meter fills up as you use Claude"
        case .remaining: "Like the battery: the meter empties as you use Claude"
        }
    }
}

public enum MeterSource: String, CaseIterable, Sendable {
    case closest
    case week
    case session

    public var title: String {
        switch self {
        case .closest: "Closest Limit"
        case .week: "Week"
        case .session: "5-Hour Session"
        }
    }
}

public enum RefreshInterval: Int, CaseIterable, Sendable {
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case manual = 0

    public var title: String {
        switch self {
        case .oneMinute: "Every minute"
        case .twoMinutes: "Every 2 minutes"
        case .fiveMinutes: "Every 5 minutes"
        case .fifteenMinutes: "Every 15 minutes"
        case .manual: "Manually"
        }
    }

    public var seconds: TimeInterval? {
        self == .manual ? nil : TimeInterval(rawValue)
    }
}

public enum SwitchTarget: String, CaseIterable, Sendable {
    case mostRoom = "best"
    case resetsSoonest = "weekly-first"

    public var title: String {
        switch self {
        case .mostRoom: "Account with the most room"
        case .resetsSoonest: "Account that resets soonest"
        }
    }
}

public enum WarningThreshold {
    public static let choices = [75, 80, 85, 90, 95]
    public static let standard = 85
}

public enum AutoSwitchThreshold {
    public static let range = 50 ... 99
    public static let standard = 90

    public static func clamped(_ value: Double) -> Int {
        min(max(Int(value.rounded()), range.lowerBound), range.upperBound)
    }
}
