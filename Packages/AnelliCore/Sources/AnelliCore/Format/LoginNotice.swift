import Foundation

public enum LoginNotice {
    public static func text(for account: Account, now: Date, calendar: Calendar = .autoupdatingCurrent) -> String? {
        guard account.needsSignIn(now: now) else { return nil }
        if account.health == .signInAgain {
            return "Signed out. Sign in again to keep using it."
        }
        guard let expiresAt = account.loginExpiresAt else { return nil }
        if expiresAt <= now {
            return "Login expired"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: expiresAt)).day ?? 0
        switch days {
        case 0: return "Login expires today"
        case 1: return "Login expires tomorrow"
        default: return "Login expires in \(days) days"
        }
    }
}
