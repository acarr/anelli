import Foundation

public struct MeterOptions: Equatable, Sendable {
    public var style: IconStyle
    public var visibility: PercentVisibility
    public var mode: PercentMode
    public var source: MeterSource
    public var warnAt: Int
    public var orangeNearLimit: Bool
    public var showName: Bool

    public init(
        style: IconStyle = .ring,
        visibility: PercentVisibility = .nearLimit,
        mode: PercentMode = .used,
        source: MeterSource = .closest,
        warnAt: Int = WarningThreshold.standard,
        orangeNearLimit: Bool = true,
        showName: Bool = false
    ) {
        self.style = style
        self.visibility = visibility
        self.mode = mode
        self.source = source
        self.warnAt = warnAt
        self.orangeNearLimit = orangeNearLimit
        self.showName = showName
    }
}

public struct MeterDisplay: Equatable, Sendable {
    public var style: IconStyle
    public var fill: Double
    public var secondFill: Double?
    public var percentText: String?
    public var isNearLimit: Bool
    public var isOrange: Bool
    public var name: String?

    public init(
        style: IconStyle,
        fill: Double,
        secondFill: Double?,
        percentText: String?,
        isNearLimit: Bool,
        isOrange: Bool,
        name: String?
    ) {
        self.style = style
        self.fill = fill
        self.secondFill = secondFill
        self.percentText = percentText
        self.isNearLimit = isNearLimit
        self.isOrange = isOrange
        self.name = name
    }

    public static func make(for account: Account, options: MeterOptions) -> MeterDisplay {
        let reading = reading(for: account, source: options.source)
        let used = reading?.usedPercent ?? 0
        let nearLimit = used >= options.warnAt
        let shown = options.mode == .used ? used : 100 - used
        let showsPercent = options.style == .numberOnly || options.visibility == .always
            || (options.visibility == .nearLimit && nearLimit)
        return MeterDisplay(
            style: options.style,
            fill: fill(account.week ?? reading, style: options.style, mode: options.mode, fallback: shown),
            secondFill: options.style == .twoBars ? account.session.map { fraction($0.usedPercent, mode: options.mode) } : nil,
            percentText: showsPercent ? "\(shown)%" : nil,
            isNearLimit: nearLimit,
            isOrange: nearLimit && options.orangeNearLimit,
            name: options.showName ? account.name : nil
        )
    }

    public static func idle(style: IconStyle) -> MeterDisplay {
        MeterDisplay(
            style: style,
            fill: 0,
            secondFill: nil,
            percentText: style == .numberOnly ? "--" : nil,
            isNearLimit: false,
            isOrange: false,
            name: nil
        )
    }

    public static func reading(for account: Account, source: MeterSource) -> UsageLimit? {
        switch source {
        case .closest: account.closest
        case .week: account.week ?? account.closest
        case .session: account.session ?? account.closest
        case let .model(name): account.limits.first { $0.kind == .model(name) } ?? account.closest
        }
    }

    public static func fraction(_ used: Int, mode: PercentMode) -> Double {
        let shown = mode == .used ? used : 100 - used
        return Double(min(max(shown, 0), 100)) / 100
    }

    private static func fill(_ week: UsageLimit?, style: IconStyle, mode: PercentMode, fallback shown: Int) -> Double {
        guard style == .twoBars else { return Double(shown) / 100 }
        return week.map { fraction($0.usedPercent, mode: mode) } ?? 0
    }
}
