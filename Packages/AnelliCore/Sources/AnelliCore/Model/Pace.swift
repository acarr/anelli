import Foundation

public enum Pace: CaseIterable, Equatable, Sendable {
    case under
    case even
    case over

    static let tolerance = 5.0
    static let earliestShareOfWindow = 0.03

    public init?(_ limit: UsageLimit, now: Date) {
        guard let window = limit.kind.paceWindow, let resetsAt = limit.resetsAt else { return nil }
        let elapsed = window - resetsAt.timeIntervalSince(now)
        guard elapsed >= window * Self.earliestShareOfWindow, elapsed <= window else { return nil }
        let evenSpread = elapsed / window * 100
        let ahead = Double(limit.usedPercent) - evenSpread
        if ahead > Self.tolerance {
            self = .over
        } else if ahead < -Self.tolerance {
            self = .under
        } else {
            self = .even
        }
    }

    public var label: String {
        switch self {
        case .under: "Under pace"
        case .even: "On pace"
        case .over: "Over pace"
        }
    }

    var spoken: String {
        label.lowercased()
    }
}

extension UsageLimit.Kind {
    var paceWindow: TimeInterval? {
        switch self {
        case .week, .model: 7 * 24 * 60 * 60
        case .session: nil
        }
    }
}
