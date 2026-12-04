import Foundation

public struct UsageAlert: Equatable, Sendable {
    public let identifier: String
    public let title: String
    public let body: String

    public static func switched(from: AccountReference?, to: AccountReference?, accounts: [Account]) -> UsageAlert {
        let target = name(of: to, in: accounts) ?? "another account"
        let body = name(of: from, in: accounts).map { "\($0) was near its limit." } ?? "The active account was near its limit."
        return UsageAlert(identifier: "switch", title: "Switched to \(target)", body: body)
    }

    public static let allExhausted = UsageAlert(
        identifier: "all-exhausted",
        title: "No account to switch to",
        body: "Every account in rotation is near its limit."
    )

    static func name(of reference: AccountReference?, in accounts: [Account]) -> String? {
        guard let reference else { return nil }
        let match = accounts.first { $0.number == reference.number } ?? accounts.first { $0.email == reference.email }
        return match?.name ?? reference.email
    }
}

public struct UsageWatch: Sendable {
    public var resetText: ResetText
    private var warned: Set<String> = []
    private var lastSeen: [String: UsageLimit] = [:]

    public init(resetText: ResetText = ResetText()) {
        self.resetText = resetText
    }

    public mutating func nearLimitAlerts(for accounts: [Account], warnAt: Int, now: Date) -> [UsageAlert] {
        guard let active = accounts.first(where: \.isActive), let limit = active.closest, limit.usedPercent >= warnAt else { return [] }
        let window = "\(Self.key(active, limit))@\(limit.resetsAt?.timeIntervalSince1970 ?? 0)"
        guard warned.insert(window).inserted else { return [] }
        let reset = resetText.label(limit, now: now)
        let body = "\(Self.title(limit.kind)) \(limit.usedPercent)% used." + (reset.isEmpty ? "" : " \(reset).")
        return [UsageAlert(identifier: "near-\(window)", title: "\(active.name) is near its limit", body: body)]
    }

    public mutating func resetAlerts(for accounts: [Account], warnAt: Int) -> [UsageAlert] {
        var alerts: [UsageAlert] = []
        var seen: [String: UsageLimit] = [:]
        for account in accounts {
            for limit in account.limits {
                let key = Self.key(account, limit)
                seen[key] = limit
                guard let before = lastSeen[key], before.usedPercent >= warnAt else { continue }
                guard Self.startedOver(before: before, after: limit) else { continue }
                alerts.append(UsageAlert(
                    identifier: "reset-\(key)",
                    title: "\(account.name)’s \(Self.title(limit.kind).lowercased()) reset",
                    body: "\(account.name) is ready to use again."
                ))
            }
        }
        lastSeen = seen
        return alerts
    }

    static func startedOver(before: UsageLimit, after: UsageLimit) -> Bool {
        if let old = before.resetsAt, let new = after.resetsAt, new > old {
            return true
        }
        return after.usedPercent < before.usedPercent / 2
    }

    static func key(_ account: Account, _ limit: UsageLimit) -> String {
        "\(account.number)/\(kindKey(limit.kind))"
    }

    static func kindKey(_ kind: UsageLimit.Kind) -> String {
        switch kind {
        case .week: "week"
        case .session: "session"
        case let .model(name): "model-\(name)"
        }
    }

    static func title(_ kind: UsageLimit.Kind) -> String {
        switch kind {
        case .week: "Weekly limit"
        case .session: "5-hour limit"
        case let .model(name): "\(name) weekly limit"
        }
    }
}
