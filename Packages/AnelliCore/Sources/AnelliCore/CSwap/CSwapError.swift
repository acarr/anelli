import Foundation

public enum CSwapError: Error, Equatable, Sendable {
    case notInstalled
    case timedOut
    case failed(String)
    case unreadable(String)

    public var message: String {
        switch self {
        case .notInstalled: "claude-swap isn't installed"
        case .timedOut: "claude-swap didn't answer in time"
        case let .failed(message): message
        case let .unreadable(detail): "Couldn't read claude-swap's answer: \(detail)"
        }
    }
}
