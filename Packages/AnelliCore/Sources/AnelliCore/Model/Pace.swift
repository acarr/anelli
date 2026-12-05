import Foundation

public enum Pace: CaseIterable, Equatable, Sendable {
    case under
    case even
    case over

    static let tolerance = 5.0

    public init?(_ limit: UsageLimit) {
        guard let evenPercent = limit.evenPercent else { return nil }
        let ahead = Double(limit.usedPercent) - evenPercent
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
