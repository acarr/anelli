import Foundation
import os

@MainActor
final class ChildProcess {
    let identifier: Int32
    let lines: AsyncStream<String>
    private let process: Process

    init(executable: URL, arguments: [String], environment: [String: String]) throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        let (lines, continuation) = AsyncStream<String>.makeStream()
        try process.run()
        let reader = pipe.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            Self.forwardLines(from: reader, to: continuation)
        }
        self.process = process
        self.lines = lines
        identifier = process.processIdentifier
    }

    func terminate() {
        guard process.isRunning else { return }
        process.terminate()
    }

    nonisolated static func forwardLines(from reader: FileHandle, to continuation: AsyncStream<String>.Continuation) {
        var pending = Data()
        while true {
            let chunk = reader.availableData
            if chunk.isEmpty {
                break
            }
            pending.append(chunk)
            while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
                continuation.yield(String(decoding: pending[pending.startIndex ..< end], as: UTF8.self))
                pending.removeSubrange(pending.startIndex ... end)
            }
        }
        if !pending.isEmpty {
            continuation.yield(String(decoding: pending, as: UTF8.self))
        }
        continuation.finish()
    }
}
