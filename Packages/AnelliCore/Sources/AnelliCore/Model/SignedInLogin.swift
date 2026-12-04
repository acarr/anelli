import Foundation

public enum SignedInLogin: Equatable, Sendable {
    case unsaved(email: String, plan: String?)
    case saved(name: String)
    case signedOut

    public init(status: StatusPayload, accounts: [Account]) {
        guard let active = status.active else {
            self = .signedOut
            return
        }
        guard active.managed else {
            self = .unsaved(email: active.email, plan: active.plan?.label)
            return
        }
        let saved = accounts.first { $0.number == active.number } ?? accounts.first { $0.email == active.email }
        self = .saved(name: saved?.name ?? active.email)
    }

    public var summary: String {
        switch self {
        case .unsaved: "Claude Code is signed in to an account that isn’t saved yet."
        case let .saved(name): "Claude Code is signed in to \(name), which is already saved."
        case .signedOut: "Claude Code isn’t signed in."
        }
    }
}
