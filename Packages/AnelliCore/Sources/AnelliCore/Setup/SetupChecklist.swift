import Foundation

public enum ClaudeCodeCheck: Equatable, Sendable {
    case checking
    case missing
    case signedOut
    case signedIn(email: String)

    public init(status: ClaudeAuthStatus?) {
        guard let status else {
            self = .signedOut
            return
        }
        self = status.loggedIn ? .signedIn(email: status.email ?? "your account") : .signedOut
    }
}

public enum Installer: Equatable, Sendable {
    case uvTool(URL)
    case pipx(URL)

    public static let suggestedCommand = "uv tool install claude-swap"

    public var executable: URL {
        switch self {
        case let .uvTool(url), let .pipx(url): url
        }
    }

    public var arguments: [String] {
        switch self {
        case .uvTool: ["tool", "install", "claude-swap"]
        case .pipx: ["install", "claude-swap"]
        }
    }

    public var command: String {
        switch self {
        case .uvTool: "uv tool install claude-swap"
        case .pipx: "pipx install claude-swap"
        }
    }
}

public enum CSwapCheck: Equatable, Sendable {
    case checking
    case installed
    case missing(Installer?)
    case installing(Installer)
    case failed(String)
}

public struct SetupChecklist: Equatable, Sendable {
    public enum Step: CaseIterable, Sendable {
        case claudeCode
        case cswap
        case account
    }

    public enum Mark: Equatable, Sendable {
        case done
        case current
        case waiting
    }

    public var claudeCode: ClaudeCodeCheck
    public var cswap: CSwapCheck
    public var hasAccount: Bool

    public init(claudeCode: ClaudeCodeCheck, cswap: CSwapCheck, hasAccount: Bool) {
        self.claudeCode = claudeCode
        self.cswap = cswap
        self.hasAccount = hasAccount
    }

    public func isDone(_ step: Step) -> Bool {
        switch step {
        case .claudeCode:
            if case .signedIn = claudeCode { return true }
            return false
        case .cswap:
            return cswap == .installed
        case .account:
            return hasAccount
        }
    }

    public func mark(_ step: Step) -> Mark {
        if isDone(step) { return .done }
        return Step.allCases.first { !isDone($0) } == step ? .current : .waiting
    }

    public var canContinue: Bool {
        Step.allCases.allSatisfy(isDone)
    }

    public var claudeCodeDetail: String {
        switch claudeCode {
        case .checking: "Checking…"
        case .missing: "Install Claude Code and sign in, then come back here."
        case .signedOut: "Installed, but not signed in. Run claude in Terminal to sign in, then come back here."
        case let .signedIn(email): "Installed and signed in as \(email)"
        }
    }

    public static let cswapDetail = "The free, open-source tool that saves your logins in the Keychain and switches between them."
    public static let accountDetail = "Save the account Claude Code is signed in to, so you can switch back to it later."
}
