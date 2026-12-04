import Foundation

public enum MenuEntry: Equatable, Sendable {
    case header(String)
    case account(AccountRowContent)
    case info(String)
    case separator
    case switchToBest(isEnabled: Bool)
    case autoSwitch(threshold: Int, isOn: Bool)
    case addAccount
    case settings
    case setUp
    case quit

    public var row: AccountRowContent? {
        guard case let .account(row) = self else { return nil }
        return row
    }

    public var shapeKey: String {
        switch self {
        case .header: "header"
        case let .account(row): "account-\(row.number)-\(row.meterLines)"
        case .info: "info"
        case .separator: "separator"
        case .switchToBest: "best"
        case .autoSwitch: "auto"
        case .addAccount: "add"
        case .settings: "settings"
        case .setUp: "setup"
        case .quit: "quit"
        }
    }
}

public struct MenuState: Sendable {
    public enum Phase: Equatable, Sendable {
        case starting
        case notInstalled
        case ready
    }

    public var phase: Phase
    public var accounts: [Account]
    public var failed: Bool
    public var updatedAt: Date?
    public var autoSwitch: Bool
    public var threshold: Int
    public var target: SwitchTarget

    public init(
        phase: Phase,
        accounts: [Account],
        failed: Bool = false,
        updatedAt: Date? = nil,
        autoSwitch: Bool = false,
        threshold: Int = AutoSwitchThreshold.standard,
        target: SwitchTarget = .mostRoom
    ) {
        self.phase = phase
        self.accounts = accounts
        self.failed = failed
        self.updatedAt = updatedAt
        self.autoSwitch = autoSwitch
        self.threshold = threshold
        self.target = target
    }

    public var needsSetup: Bool {
        phase == .notInstalled || (phase == .ready && accounts.isEmpty)
    }

    public var active: Account? {
        accounts.first(where: \.isActive)
    }
}

public enum MenuPlan {
    public static let header = "Claude Accounts"

    public static func entries(
        for state: MenuState,
        style: RowStyle,
        now: Date,
        resetText: ResetText = ResetText()
    ) -> [MenuEntry] {
        if state.needsSetup {
            return [.setUp, .separator, .quit]
        }
        let rows = state.accounts.map { MenuEntry.account(AccountRowContent(account: $0, style: style, now: now, resetText: resetText)) }
        let info = InfoLine.text(
            failed: state.failed,
            autoSwitch: state.autoSwitch,
            threshold: state.threshold,
            next: AccountSelection.next(in: state.accounts, target: state.target),
            updatedAt: state.updatedAt,
            now: now
        )
        let best = AccountSelection.best(in: state.accounts)
        return [.header(header)] + rows + [
            .info(info),
            .separator,
            .switchToBest(isEnabled: best != nil && best?.isActive == false),
            .autoSwitch(threshold: state.threshold, isOn: state.autoSwitch),
            .separator,
            .addAccount,
            .settings,
            .separator,
            .quit,
        ]
    }
}

public enum MenuBarIcon: Equatable, Sendable {
    case notSetUp
    case meter(MeterDisplay)

    public static func make(for state: MenuState, options: MeterOptions) -> MenuBarIcon {
        if state.needsSetup {
            return .notSetUp
        }
        guard let active = state.active else {
            return .meter(.idle(style: options.style))
        }
        return .meter(MeterDisplay.make(for: active, options: options))
    }

    public static func spoken(for state: MenuState, source: MeterSource) -> String {
        if state.needsSetup {
            return "Not set up"
        }
        guard let active = state.active, let reading = MeterDisplay.reading(for: active, source: source) else {
            return "No account in use"
        }
        return "\(active.name), \(reading.usedPercent) percent used"
    }
}
