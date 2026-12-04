import Foundation

public enum InfoLine {
    public static let unreachable = "Couldn't reach claude-swap"

    public static func text(
        failed: Bool,
        autoSwitch: Bool,
        threshold: Int,
        next: Account?,
        updatedAt: Date?,
        now: Date
    ) -> String {
        if failed { return unreachable }
        if autoSwitch, let next { return "At \(threshold)%, switches to \(next.name)" }
        return updated(updatedAt, now: now)
    }

    public static func updated(_ updatedAt: Date?, now: Date) -> String {
        guard let updatedAt else { return "Updating…" }
        let minutes = Int(now.timeIntervalSince(updatedAt) / 60)
        if minutes < 1 { return "Updated just now" }
        if minutes < 60 { return "Updated \(minutes) min ago" }
        return "Updated \(minutes / 60) hr ago"
    }
}
