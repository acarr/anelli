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

public enum MeterSource: RawRepresentable, Hashable, Sendable {
    case closest
    case week
    case session
    case model(String)

    public init?(rawValue: String) {
        switch rawValue {
        case "closest": self = .closest
        case "week": self = .week
        case "session": self = .session
        default:
            guard rawValue.hasPrefix(Self.modelPrefix), rawValue.count > Self.modelPrefix.count else { return nil }
            self = .model(String(rawValue.dropFirst(Self.modelPrefix.count)))
        }
    }

    public var rawValue: String {
        switch self {
        case .closest: "closest"
        case .week: "week"
        case .session: "session"
        case let .model(name): Self.modelPrefix + name
        }
    }

    public var title: String {
        switch self {
        case .closest: "Closest Limit"
        case .week: "Week"
        case .session: "5-Hour Session"
        case let .model(name): name
        }
    }

    public static func choices(for accounts: [Account], keeping current: MeterSource) -> [MeterSource] {
        let modelNames = accounts.flatMap(\.limits).compactMap { limit -> String? in
            guard case let .model(name) = limit.kind else { return nil }
            return name
        }
        var choices: [MeterSource] = [.closest, .week, .session]
        for name in Set(modelNames).sorted() {
            choices.append(.model(name))
        }
        if !choices.contains(current) {
            choices.append(current)
        }
        return choices
    }

    private static let modelPrefix = "model:"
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
