import Foundation

public struct RestartBackoff: Sendable {
    public let first: Duration
    public let longest: Duration
    public let steadyRun: Duration
    private var next: Duration

    public init(first: Duration = .seconds(1), longest: Duration = .seconds(60), steadyRun: Duration = .seconds(60)) {
        self.first = first
        self.longest = longest
        self.steadyRun = steadyRun
        next = first
    }

    public mutating func delay(afterRunning uptime: Duration) -> Duration {
        if uptime >= steadyRun {
            next = first
        }
        let delay = next
        next = min(next * 2, longest)
        return delay
    }
}
