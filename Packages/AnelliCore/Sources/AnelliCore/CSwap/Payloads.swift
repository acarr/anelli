import Foundation

public struct ListPayload: Decodable, Sendable, Equatable {
    public let schemaVersion: Int
    public let activeAccountNumber: Int?
    public let accounts: [AccountRow]
}

public struct AccountRow: Decodable, Sendable, Equatable {
    public let number: Int
    public let email: String
    public let alias: String?
    public let active: Bool
    @FalseIfMissing public var disabled: Bool
    public let usageStatus: String
    public let usage: UsagePayload?
    public let lastGoodUsage: UsagePayload?
    public let usageError: String?
    public let loginExpiresAt: String?
    public let plan: PlanPayload?
    public let threshold: Double?
}

public struct UsagePayload: Decodable, Sendable, Equatable {
    public let fiveHour: WindowPayload?
    public let sevenDay: WindowPayload?
    public let scoped: [ScopedWindowPayload]?
}

public struct WindowPayload: Decodable, Sendable, Equatable {
    public let pct: Double?
    public let resetsAt: String?
    public let expectedPct: Double?
}

public struct ScopedWindowPayload: Decodable, Sendable, Equatable {
    public let name: String
    public let pct: Double?
    public let resetsAt: String?
    public let expectedPct: Double?
}

public struct PlanPayload: Decodable, Sendable, Equatable {
    public let label: String
    @FalseIfMissing public var expired: Bool
}

public struct StatusPayload: Decodable, Sendable, Equatable {
    public let schemaVersion: Int
    public let active: StatusAccount?
    public let totalManagedAccounts: Int?
}

public struct StatusAccount: Decodable, Sendable, Equatable {
    public let number: Int?
    public let email: String
    @TrueIfMissing public var managed: Bool
    public let plan: PlanPayload?
}

public struct SwitchPayload: Decodable, Sendable, Equatable {
    public let switched: Bool
    public let from: AccountReference?
    public let to: AccountReference?
    public let reason: String?
}

public struct AccountReference: Decodable, Sendable, Equatable {
    public let number: Int?
    public let email: String?

    public init(number: Int?, email: String?) {
        self.number = number
        self.email = email
    }
}

public struct ConfigPayload: Decodable, Sendable, Equatable {
    public let settings: [ConfigSetting]

    public func value(for key: String) -> ConfigValue? {
        settings.first { $0.key == key }?.value
    }
}

public struct ConfigSetting: Decodable, Sendable, Equatable {
    public let key: String
    public let value: ConfigValue
}

public enum ConfigValue: Decodable, Sendable, Equatable {
    case number(Double)
    case text(String)
    case flag(Bool)
    case missing

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .missing
        } else if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else {
            self = .missing
        }
    }

    public var number: Double? {
        if case let .number(value) = self { return value }
        return nil
    }

    public var text: String? {
        if case let .text(value) = self { return value }
        return nil
    }
}

public struct ErrorEnvelope: Decodable, Sendable, Equatable {
    public struct Details: Decodable, Sendable, Equatable {
        public let type: String
        public let message: String
    }

    public let error: Details
}

public struct ClaudeAuthStatus: Decodable, Sendable, Equatable {
    public let loggedIn: Bool
    public let email: String?
    public let subscriptionType: String?
}
