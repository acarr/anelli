import Foundation
import os

public struct CommandResult: Sendable, Equatable {
    public var status: Int32
    public var output: Data
    public var errorOutput: Data
    public var timedOut: Bool

    public init(status: Int32, output: Data, errorOutput: Data = Data(), timedOut: Bool = false) {
        self.status = status
        self.output = output
        self.errorOutput = errorOutput
        self.timedOut = timedOut
    }

    public var errorText: String {
        String(decoding: errorOutput, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public protocol CommandRunning: Sendable {
    func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async throws -> CommandResult
}

public struct ProcessRunner: CommandRunning {
    public var environment: [String: String]

    public init(environment: [String: String] = ProcessRunner.toolEnvironment()) {
        self.environment = environment
    }

    public static func toolEnvironment(
        base: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory()
    ) -> [String: String] {
        var environment = base
        let extra = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        let existing = (base["PATH"] ?? "").split(separator: ":").map(String.init)
        environment["PATH"] = (extra + existing.filter { !extra.contains($0) }).joined(separator: ":")
        environment["NO_COLOR"] = "1"
        environment["TERM"] = "dumb"
        environment["PYTHONUNBUFFERED"] = "1"
        return environment
    }

    public func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async throws -> CommandResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let inputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        process.standardInput = inputPipe

        let exit = AsyncStream<Int32> { continuation in
            process.terminationHandler = { finished in
                continuation.yield(finished.terminationStatus)
                continuation.finish()
            }
        }
        try process.run()
        if let input {
            inputPipe.fileHandleForWriting.write(Data(input.utf8))
        }
        try? inputPipe.fileHandleForWriting.close()

        async let output = Self.readAll(outputPipe.fileHandleForReading)
        async let errorOutput = Self.readAll(errorPipe.fileHandleForReading)
        let timedOut = OSAllocatedUnfairLock(initialState: false)
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            timedOut.withLock { $0 = true }
            process.terminate()
            try await Task.sleep(for: .seconds(2))
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        var status: Int32 = -1
        for await code in exit {
            status = code
        }
        watchdog.cancel()
        return await CommandResult(
            status: status,
            output: output,
            errorOutput: errorOutput,
            timedOut: timedOut.withLock { $0 }
        )
    }

    private static func readAll(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }
}
