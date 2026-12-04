import Foundation

public struct ResetText: Sendable {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        self.locale = locale
    }

    public enum When: Equatable, Sendable {
        case ready
        case within(minutes: Int)
        case weekday(Date)
        case date(Date)
    }

    public func when(_ limit: UsageLimit?, now: Date) -> When? {
        guard let limit else { return nil }
        guard limit.usedPercent > 0, let resetsAt = limit.resetsAt, resetsAt > now else { return .ready }
        let seconds = resetsAt.timeIntervalSince(now)
        if seconds < Self.countdownWindow { return .within(minutes: Int((seconds / 60).rounded(.up))) }
        let startOfToday = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: resetsAt)).day ?? 0
        return days < 7 ? .weekday(resetsAt) : .date(resetsAt)
    }

    public func label(_ limit: UsageLimit?, now: Date) -> String {
        switch when(limit, now: now) {
        case nil: ""
        case .ready: "Ready"
        case let .within(minutes): "Resets in " + format(minutes: minutes, width: .narrow)
        case let .weekday(date): "Resets " + format(date, template: "EEE")
        case let .date(date): "Resets " + format(date, template: "MMMd")
        }
    }

    public func spoken(_ limit: UsageLimit?, now: Date) -> String {
        switch when(limit, now: now) {
        case nil: ""
        case .ready: "ready"
        case let .within(minutes): "resets in " + format(minutes: minutes, width: .wide)
        case let .weekday(date): "resets " + format(date, template: "EEEE")
        case let .date(date): "resets " + format(date, template: "MMMMd")
        }
    }

    private static let countdownWindow: TimeInterval = 24 * 60 * 60

    private func format(minutes: Int, width: Duration.UnitsFormatStyle.UnitWidth) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: width).locale(locale))
    }

    private func format(_ date: Date, template: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
