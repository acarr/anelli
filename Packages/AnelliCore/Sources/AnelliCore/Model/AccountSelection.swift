import Foundation

public enum AccountSelection {
    public static func best(in accounts: [Account]) -> Account? {
        candidates(in: accounts).min { roomOrder($0, $1) }
    }

    public static func next(in accounts: [Account], target: SwitchTarget) -> Account? {
        let others = candidates(in: accounts).filter { !$0.isActive }
        switch target {
        case .mostRoom:
            return others.min { roomOrder($0, $1) }
        case .resetsSoonest:
            let open = others.filter { ($0.closest?.usedPercent ?? 100) < 100 }
            return open.min { resetOrder($0, $1) } ?? others.min { roomOrder($0, $1) }
        }
    }

    private static func candidates(in accounts: [Account]) -> [Account] {
        accounts.filter { $0.inRotation && $0.closest != nil && $0.health != .signInAgain && $0.health != .apiKey }
    }

    private static func roomOrder(_ first: Account, _ second: Account) -> Bool {
        let firstUsed = first.closest?.usedPercent ?? 100
        let secondUsed = second.closest?.usedPercent ?? 100
        if firstUsed != secondUsed { return firstUsed < secondUsed }
        return first.number < second.number
    }

    private static func resetOrder(_ first: Account, _ second: Account) -> Bool {
        let firstReset = first.week?.resetsAt ?? .distantFuture
        let secondReset = second.week?.resetsAt ?? .distantFuture
        if firstReset != secondReset { return firstReset < secondReset }
        return roomOrder(first, second)
    }
}
