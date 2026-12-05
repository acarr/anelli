import Foundation

public actor DemoCSwap: CommandRunning {
    public enum Scenario: String, CaseIterable, Sendable {
        case standard
        case nearLimit
        case signInAgain
        case empty
    }

    struct Slot {
        var number: Int
        var email: String
        var alias: String?
        var plan: String
        var session: (used: Double, resetsIn: TimeInterval?)?
        var week: (used: Double, resetsIn: TimeInterval)
        var fable: Double?
        var disabled = false
        var signInAgain = false
    }

    private var slots: [Slot]
    private var activeNumber: Int?
    private var unsavedLogin: (email: String, plan: String)?
    private var settings: [String: String] = ["autoswitch.threshold": "90.0", "autoswitch.strategy": "best"]
    private let now: @Sendable () -> Date
    public private(set) var calls: [[String]] = []

    public init(scenario: Scenario = .standard, now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
        slots = Self.slots(for: scenario)
        activeNumber = scenario == .nearLimit ? 2 : slots.first?.number
        unsavedLogin = scenario == .empty ? ("new@example.com", "Pro") : nil
    }

    public func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async -> CommandResult {
        calls.append(arguments)
        switch arguments.first {
        case "list": return json(listPayload())
        case "status": return json(statusPayload())
        case "switch": return switchAccount(arguments)
        case "add": return add(arguments)
        case "remove": return update(arguments) { slots, number in slots.removeAll { $0.number == number } }
        case "enable": return update(arguments) { slots, number in Self.setDisabled(&slots, number, disabled: false) }
        case "disable": return update(arguments) { slots, number in Self.setDisabled(&slots, number, disabled: true) }
        case "alias": return rename(arguments)
        case "config": return config(arguments)
        case "--version": return CommandResult(status: 0, output: Data("cswap 1.4.0 (demo)\n".utf8))
        default: return failure("unknown command")
        }
    }

    private static func setDisabled(_ slots: inout [Slot], _ number: Int, disabled: Bool) {
        guard let position = slots.firstIndex(where: { $0.number == number }) else { return }
        slots[position].disabled = disabled
    }

    private func update(_ arguments: [String], _ change: (inout [Slot], Int) -> Void) -> CommandResult {
        guard arguments.count > 1, let number = Int(arguments[1]), slots.contains(where: { $0.number == number }) else {
            return failure("Account does not exist")
        }
        var updated = slots
        change(&updated, number)
        slots = updated
        return CommandResult(status: 0, output: Data())
    }

    private func switchAccount(_ arguments: [String]) -> CommandResult {
        let from = activeNumber
        if arguments.contains("--strategy") {
            let open = slots.filter { !$0.disabled && !$0.signInAgain }
            activeNumber = open.min { Self.closest($0) < Self.closest($1) }?.number ?? activeNumber
        } else if arguments.count > 1, let number = Int(arguments[1]), slots.contains(where: { $0.number == number }) {
            activeNumber = number
        } else {
            return failure("Account does not exist")
        }
        return json([
            "schemaVersion": 1,
            "switched": from != activeNumber,
            "from": reference(from),
            "to": reference(activeNumber),
        ])
    }

    private func add(_ arguments: [String]) -> CommandResult {
        guard let login = unsavedLogin else { return failure("This account is already saved.") }
        let alias = arguments.firstIndex(of: "--alias").flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        let number = (slots.map(\.number).max() ?? 0) + 1
        slots.append(Slot(number: number, email: login.email, alias: alias, plan: login.plan, session: (0, nil), week: (0, 6 * 86400)))
        activeNumber = number
        unsavedLogin = nil
        return CommandResult(status: 0, output: Data())
    }

    private func rename(_ arguments: [String]) -> CommandResult {
        guard arguments.count > 2, let number = Int(arguments[1]) else { return failure("usage: alias <num> <name>") }
        let alias = arguments[2] == "--unset" ? nil : arguments[2].lowercased()
        if let alias, !alias.allSatisfy(Self.aliasCharacters.contains) {
            return failure("alias '\(arguments[2])' may only contain letters, digits, '-', '_', and '.'")
        }
        return update(arguments) { slots, _ in
            let position = slots.firstIndex { $0.number == number } ?? 0
            slots[position].alias = alias
        }
    }

    private static let aliasCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789_.-")

    private func config(_ arguments: [String]) -> CommandResult {
        if arguments.count >= 4, arguments[1] == "set" {
            settings[arguments[2]] = arguments[3]
            return CommandResult(status: 0, output: Data())
        }
        let entries: [[String: Any]] = settings.keys.sorted().map { key in
            let value = settings[key] ?? ""
            return ["key": key, "value": Double(value).map { $0 as Any } ?? value, "isSet": true]
        }
        return json(["schemaVersion": 1, "settings": entries])
    }

    private func listPayload() -> [String: Any] {
        [
            "schemaVersion": 1,
            "activeAccountNumber": activeNumber.map { $0 as Any } ?? NSNull(),
            "accounts": slots.map(row),
        ]
    }

    private func statusPayload() -> [String: Any] {
        if let unsavedLogin {
            let account: [String: Any] = ["email": unsavedLogin.email, "managed": false, "plan": ["label": unsavedLogin.plan]]
            return ["schemaVersion": 1, "active": account, "totalManagedAccounts": slots.count]
        }
        guard let active = slots.first(where: { $0.number == activeNumber }) else {
            return ["schemaVersion": 1, "active": NSNull(), "totalManagedAccounts": slots.count]
        }
        var account = row(active)
        account["managed"] = true
        return ["schemaVersion": 1, "active": account, "totalManagedAccounts": slots.count]
    }

    private func row(_ slot: Slot) -> [String: Any] {
        var usage: [String: Any] = ["sevenDay": weeklyWindow(slot.week.used, resetsIn: slot.week.resetsIn)]
        if let session = slot.session {
            usage["fiveHour"] = window(session.used, resetsIn: session.resetsIn)
        }
        if let fable = slot.fable {
            usage["scoped"] = [weeklyWindow(fable, resetsIn: slot.week.resetsIn).merging(["name": "Fable"]) { first, _ in first }]
        }
        var row: [String: Any] = [
            "number": slot.number,
            "email": slot.email,
            "active": slot.number == activeNumber,
            "usageStatus": slot.signInAgain ? "relogin_required" : "ok",
            "usage": slot.signInAgain ? NSNull() : usage,
            "plan": ["label": slot.plan, "tier": "demo", "expired": false],
        ]
        if slot.signInAgain { row["lastGoodUsage"] = usage }
        if let alias = slot.alias { row["alias"] = alias }
        if slot.disabled { row["disabled"] = true }
        return row
    }

    private func window(_ used: Double, resetsIn: TimeInterval?) -> [String: Any] {
        let reset: Any = resetsIn.map { Date.ISO8601FormatStyle().format(now().addingTimeInterval($0)) } ?? NSNull()
        return ["pct": used, "resetsAt": reset]
    }

    private func weeklyWindow(_ used: Double, resetsIn: TimeInterval) -> [String: Any] {
        var window = window(used, resetsIn: resetsIn)
        let elapsed = Self.week - resetsIn
        if elapsed >= Self.quietAfterReset {
            window["expectedPct"] = (elapsed / Self.week * 1000).rounded() / 10
        }
        return window
    }

    private static let week: TimeInterval = 7 * 24 * 3600
    private static let quietAfterReset: TimeInterval = 24 * 3600

    private func reference(_ number: Int?) -> Any {
        guard let slot = slots.first(where: { $0.number == number }) else { return NSNull() }
        return ["number": slot.number, "email": slot.email]
    }

    private func json(_ object: [String: Any]) -> CommandResult {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return CommandResult(status: 0, output: data)
    }

    private func failure(_ message: String) -> CommandResult {
        let envelope: [String: Any] = ["schemaVersion": 1, "error": ["type": "DemoError", "message": message]]
        let data = (try? JSONSerialization.data(withJSONObject: envelope)) ?? Data()
        return CommandResult(status: 1, output: data, errorOutput: Data(message.utf8))
    }

    private static func closest(_ slot: Slot) -> Double {
        max(slot.week.used, slot.session?.used ?? 0)
    }

    private static func slots(for scenario: Scenario) -> [Slot] {
        let hour: TimeInterval = 3600
        var slots = [
            Slot(number: 1, email: "work@example.com", alias: "Work", plan: "Ultra", session: nil, week: (61, 4 * 24 * hour), fable: 34),
            Slot(
                number: 2, email: "personal@example.com", alias: "Personal", plan: "Pro",
                session: (8, 2 * hour), week: (23, 2 * 24 * hour)
            ),
            Slot(number: 3, email: "backup@example.com", alias: "Backup", plan: "Max", session: (0, nil), week: (4, 6 * 24 * hour)),
        ]
        switch scenario {
        case .standard:
            break
        case .nearLimit:
            slots[1].session = (88, 3 * hour)
            slots[1].week = (47, 2 * 24 * hour)
        case .signInAgain:
            slots[2].signInAgain = true
        case .empty:
            slots = []
        }
        return slots
    }
}
