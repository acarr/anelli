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
        case today(Date)
        case weekday(Date)
        case date(Date)
    }

    public func when(_ limit: UsageLimit?, now: Date) -> When? {
        guard let limit else { return nil }
        guard limit.usedPercent > 0, let resetsAt = limit.resetsAt, resetsAt > now else { return .ready }
        if calendar.isDate(resetsAt, inSameDayAs: now) { return .today(resetsAt) }
        let startOfToday = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: resetsAt)).day ?? 0
        return days < 7 ? .weekday(resetsAt) : .date(resetsAt)
    }

    public func label(_ limit: UsageLimit?, now: Date) -> String {
        switch when(limit, now: now) {
        case nil: ""
        case .ready: "Ready"
        case let .today(date): "Resets " + format(date, template: "jmm")
        case let .weekday(date): "Resets " + format(date, template: "EEE")
        case let .date(date): "Resets " + format(date, template: "MMMd")
        }
    }

    public func spoken(_ limit: UsageLimit?, now: Date) -> String {
        switch when(limit, now: now) {
        case nil: ""
        case .ready: "ready"
        case let .today(date): "resets at " + format(date, template: "jmm")
        case let .weekday(date): "resets " + format(date, template: "EEEE")
        case let .date(date): "resets " + format(date, template: "MMMMd")
        }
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
