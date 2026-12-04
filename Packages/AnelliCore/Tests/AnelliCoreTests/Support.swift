@testable import AnelliCore
import Foundation
import Testing

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.resourceURL).appending(path: "Fixtures/\(name)")
        return try Data(contentsOf: url)
    }

    static func text(_ name: String) throws -> String {
        try String(decoding: data(name), as: UTF8.self)
    }

    static func accounts(_ name: String) throws -> [Account] {
        try JSONDecoder().decode(ListPayload.self, from: data(name)).accounts.map(Account.init(row:))
    }
}

enum Clock {
    static let now = Date(timeIntervalSince1970: 1_796_403_600)

    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    static let english = Locale(identifier: "en_US_POSIX")
}

actor RecordingRunner: CommandRunning {
    struct Call: Equatable {
        let arguments: [String]
        let input: String?
    }

    private(set) var calls: [Call] = []
    private let result: CommandResult

    init(result: CommandResult = CommandResult(status: 0, output: Data())) {
        self.result = result
    }

    init(fixture: String, status: Int32 = 0) throws {
        result = try CommandResult(status: status, output: Fixture.data(fixture))
    }

    func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async throws -> CommandResult {
        calls.append(Call(arguments: arguments, input: input))
        return result
    }
}

func limit(_ kind: UsageLimit.Kind, _ used: Int, resetsIn: TimeInterval? = 3600) -> UsageLimit {
    UsageLimit(kind: kind, usedPercent: used, resetsAt: resetsIn.map { Clock.now.addingTimeInterval($0) })
}

func account(_ number: Int, _ limits: [UsageLimit], active: Bool = false, inRotation: Bool = true) -> Account {
    Account(number: number, name: "Account \(number)", email: "a\(number)@example.com", limits: limits, isActive: active, inRotation: inRotation)
}
