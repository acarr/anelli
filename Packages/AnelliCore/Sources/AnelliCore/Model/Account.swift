import Foundation

public struct UsageLimit: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case week
        case session
        case model(String)
    }

    public let kind: Kind
    public var usedPercent: Int
    public var resetsAt: Date?
    public var evenPercent: Double?

    public init(kind: Kind, usedPercent: Int, resetsAt: Date?, evenPercent: Double? = nil) {
        self.kind = kind
        self.usedPercent = min(max(usedPercent, 0), 100)
        self.resetsAt = resetsAt
        self.evenPercent = evenPercent
    }
}

public enum UsageHealth: Equatable, Sendable {
    case current
    case stale
    case signInAgain
    case apiKey
}

public struct Account: Identifiable, Equatable, Sendable {
    public let number: Int
    public var name: String
    public var email: String
    public var alias: String?
    public var plan: String?
    public var limits: [UsageLimit]
    public var isActive: Bool
    public var inRotation: Bool
    public var health: UsageHealth
    public var loginExpiresAt: Date?

    public var id: String { String(number) }

    public init(
        number: Int,
        name: String,
        email: String,
        alias: String? = nil,
        plan: String? = nil,
        limits: [UsageLimit],
        isActive: Bool,
        inRotation: Bool = true,
        health: UsageHealth = .current,
        loginExpiresAt: Date? = nil
    ) {
        self.number = number
        self.name = name
        self.email = email
        self.alias = alias
        self.plan = plan
        self.limits = limits
        self.isActive = isActive
        self.inRotation = inRotation
        self.health = health
        self.loginExpiresAt = loginExpiresAt
    }

    public var week: UsageLimit? { limits.first { $0.kind == .week } }
    public var session: UsageLimit? { limits.first { $0.kind == .session } }

    public var closest: UsageLimit? {
        limits.max { $0.usedPercent < $1.usedPercent }
    }

    public func needsSignIn(now: Date, warningWindow: TimeInterval = 3 * 24 * 3600) -> Bool {
        if health == .signInAgain { return true }
        guard let loginExpiresAt else { return false }
        return loginExpiresAt.timeIntervalSince(now) < warningWindow
    }
}

extension Account {
    public init(row: AccountRow) {
        let usage = row.usage ?? row.lastGoodUsage
        let trimmedAlias = row.alias?.trimmingCharacters(in: .whitespaces)
        let alias = trimmedAlias?.isEmpty == false ? trimmedAlias : nil
        self.init(
            number: row.number,
            name: alias ?? row.email,
            email: row.email,
            alias: alias,
            plan: row.plan?.label,
            limits: Self.limits(from: usage),
            isActive: row.active,
            inRotation: !row.disabled,
            health: Self.health(status: row.usageStatus, hasUsage: row.usage != nil),
            loginExpiresAt: row.loginExpiresAt.flatMap(CSwapDate.parse)
        )
    }

    static func limits(from usage: UsagePayload?) -> [UsageLimit] {
        guard let usage else { return [] }
        var limits: [UsageLimit] = []
        if let window = usage.sevenDay, let limit = UsageLimit(kind: .week, window: window) {
            limits.append(limit)
        }
        if let window = usage.fiveHour, let limit = UsageLimit(kind: .session, window: window) {
            limits.append(limit)
        }
        for window in usage.scoped ?? [] {
            let payload = WindowPayload(pct: window.pct, resetsAt: window.resetsAt, expectedPct: window.expectedPct)
            if let limit = UsageLimit(kind: .model(window.name), window: payload) {
                limits.append(limit)
            }
        }
        return limits
    }

    static func health(status: String, hasUsage: Bool) -> UsageHealth {
        switch status {
        case "ok": .current
        case "relogin_required", "no_credentials": .signInAgain
        case "api_key": .apiKey
        default: hasUsage ? .current : .stale
        }
    }
}

extension UsageLimit {
    init?(kind: Kind, window: WindowPayload) {
        guard let percent = window.pct else { return nil }
        self.init(
            kind: kind,
            usedPercent: Int(percent.rounded()),
            resetsAt: window.resetsAt.flatMap(CSwapDate.parse),
            evenPercent: window.expectedPct
        )
    }
}
