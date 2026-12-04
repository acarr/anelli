import Foundation

public struct RowStyle: Equatable, Sendable {
    public var warnAt: Int
    public var orangeNearLimit: Bool

    public init(warnAt: Int = WarningThreshold.standard, orangeNearLimit: Bool = true) {
        self.warnAt = warnAt
        self.orangeNearLimit = orangeNearLimit
    }

    public func isOrange(_ usedPercent: Int) -> Bool {
        orangeNearLimit && usedPercent >= warnAt
    }
}

public struct MeterColumn: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case week
        case session
        case model(String)
    }

    public let kind: Kind
    public let usedPercent: Int
    public let isOrange: Bool

    public var label: String {
        switch kind {
        case .week: "Wk"
        case .session: "5h"
        case let .model(name): name
        }
    }

    var spokenName: String {
        switch kind {
        case .week: "weekly"
        case .session: "5-hour"
        case let .model(name): name
        }
    }

    public var percentText: String {
        "\(usedPercent)%"
    }

    public var fill: Double {
        Double(usedPercent) / 100
    }

    init(limit: UsageLimit, kind: Kind, style: RowStyle) {
        self.kind = kind
        usedPercent = limit.usedPercent
        isOrange = style.isOrange(limit.usedPercent)
    }
}

public struct AccountRowContent: Equatable, Sendable, Identifiable {
    public let number: Int
    public let name: String
    public let plan: String?
    public let status: String
    public let isActive: Bool
    public let week: MeterColumn?
    public let session: MeterColumn?
    public let models: [MeterColumn]
    public let accessibilityLabel: String

    public var id: Int {
        number
    }

    public var leftColumn: [MeterColumn] {
        [week].compactMap(\.self) + models
    }

    public var meterLines: Int {
        max(leftColumn.count, session == nil ? 0 : 1, 1)
    }

    public init(account: Account, style: RowStyle, now: Date, resetText: ResetText = ResetText()) {
        number = account.number
        name = account.name
        plan = account.plan
        isActive = account.isActive
        week = account.week.map { MeterColumn(limit: $0, kind: .week, style: style) }
        session = account.session.map { MeterColumn(limit: $0, kind: .session, style: style) }
        models = account.limits.compactMap { limit in
            guard case let .model(name) = limit.kind else { return nil }
            return MeterColumn(limit: limit, kind: .model(name), style: style)
        }
        status = Self.status(for: account, now: now, resetText: resetText)
        let meters = [week, session].compactMap(\.self) + models
        accessibilityLabel = Self.spoken(account: account, meters: meters, now: now, resetText: resetText)
    }

    static func status(for account: Account, now: Date, resetText: ResetText) -> String {
        switch account.health {
        case .signInAgain: return "Sign in again"
        case .apiKey: return "API key"
        case .current, .stale: break
        }
        guard account.closest != nil else { return "Usage unavailable" }
        return resetText.label(account.closest, now: now)
    }

    static func spoken(account: Account, meters: [MeterColumn], now: Date, resetText: ResetText) -> String {
        var parts = [account.name]
        if let plan = account.plan {
            parts.append("\(plan) plan")
        }
        for meter in meters {
            parts.append("\(meter.spokenName) \(meter.usedPercent) percent used")
        }
        switch account.health {
        case .signInAgain:
            parts.append("sign in again")
        case .apiKey:
            parts.append("API key")
        case .current, .stale:
            let reset = resetText.spoken(account.closest, now: now)
            if !reset.isEmpty {
                parts.append(reset)
            }
        }
        return parts.joined(separator: ", ")
    }
}
