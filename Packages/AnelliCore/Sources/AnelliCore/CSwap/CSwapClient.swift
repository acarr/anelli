import Foundation

public struct CSwapClient: Sendable {
    public let executable: URL
    private let runner: any CommandRunning
    private let timeout: Duration

    public init(executable: URL, runner: any CommandRunning = ProcessRunner(), timeout: Duration = .seconds(10)) {
        self.executable = executable
        self.runner = runner
        self.timeout = timeout
    }

    public func accounts() async throws -> [Account] {
        try await list().accounts.map(Account.init(row:))
    }

    public func list() async throws -> ListPayload {
        try await decode(ListPayload.self, arguments: ["list", "--json"])
    }

    public func status() async throws -> StatusPayload {
        try await decode(StatusPayload.self, arguments: ["status", "--json"])
    }

    public func switchTo(_ number: Int) async throws -> SwitchPayload {
        try await decode(SwitchPayload.self, arguments: ["switch", String(number), "--json"])
    }

    public func switchToBest() async throws -> SwitchPayload {
        try await decode(SwitchPayload.self, arguments: ["switch", "--strategy", "best", "--json"])
    }

    public func add(alias: String?) async throws {
        var arguments = ["add"]
        if let alias, !alias.isEmpty {
            arguments += ["--alias", alias]
        }
        try await perform(arguments)
    }

    public func remove(_ number: Int) async throws {
        try await perform(["remove", String(number)], input: "y\n")
    }

    public func setRotation(_ number: Int, included: Bool) async throws {
        try await perform([included ? "enable" : "disable", String(number)])
    }

    public func rename(_ number: Int, to alias: String?) async throws {
        let trimmed = alias?.trimmingCharacters(in: .whitespaces) ?? ""
        try await perform(["alias", String(number), trimmed.isEmpty ? "--unset" : trimmed])
    }

    public func config() async throws -> ConfigPayload {
        try await decode(ConfigPayload.self, arguments: ["config", "--json"])
    }

    public func setConfig(_ key: String, to value: String) async throws {
        try await perform(["config", "set", key, value])
    }

    public func version() async throws -> String {
        let result = try await execute(["--version"])
        let text = String(decoding: result.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.split(separator: " ").last.map(String.init) ?? text
    }

    private func perform(_ arguments: [String], input: String? = nil) async throws {
        _ = try await execute(arguments, input: input)
    }

    private func decode<Payload: Decodable>(_ type: Payload.Type, arguments: [String]) async throws -> Payload {
        let result = try await execute(arguments)
        do {
            return try JSONDecoder().decode(type, from: result.output)
        } catch {
            throw CSwapError.unreadable(String(describing: error))
        }
    }

    private func execute(_ arguments: [String], input: String? = nil) async throws -> CommandResult {
        let result: CommandResult
        do {
            result = try await runner.run(executable, arguments: arguments, input: input, timeout: timeout)
        } catch {
            throw CSwapError.notInstalled
        }
        if result.timedOut { throw CSwapError.timedOut }
        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: result.output) {
            throw CSwapError.failed(Self.sentence(from: envelope.error.message))
        }
        guard result.status == 0 else {
            let lastLine = result.errorText.split(separator: "\n").last.map { Self.sentence(from: String($0)) }
            throw CSwapError.failed(lastLine ?? "claude-swap stopped with code \(result.status)")
        }
        return result
    }

    static func sentence(from line: String) -> String {
        let message = line.hasPrefix(errorPrefix) ? String(line.dropFirst(errorPrefix.count)) : line
        return message.prefix(1).uppercased() + message.dropFirst()
    }

    private static let errorPrefix = "Error: "
}
