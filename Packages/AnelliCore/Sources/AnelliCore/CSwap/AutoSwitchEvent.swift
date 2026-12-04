import Foundation

public enum AutoSwitchEvent: Equatable, Sendable {
    case switched(from: AccountReference?, to: AccountReference?)
    case quarantined(email: String)
    case allExhausted
    case failed(String)
    case other(String)

    private struct Line: Decodable {
        let event: String
        let from: AccountReference?
        let to: AccountReference?
        let email: String?
        let message: String?
        @FalseIfMissing var dryRun: Bool
    }

    public static func parse(_ line: String) -> AutoSwitchEvent? {
        guard let data = line.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Line.self, from: data) else { return nil }
        switch decoded.event {
        case "switch" where !decoded.dryRun:
            return .switched(from: decoded.from, to: decoded.to)
        case "account-quarantined":
            return .quarantined(email: decoded.email ?? "")
        case "all-exhausted":
            return .allExhausted
        case "error":
            return .failed(decoded.message ?? "")
        default:
            return .other(decoded.event)
        }
    }
}
