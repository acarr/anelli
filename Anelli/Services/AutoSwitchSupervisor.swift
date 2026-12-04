import AnelliCore
import Foundation
import os

@MainActor
final class AutoSwitchSupervisor {
    typealias Launch = @MainActor (URL) throws -> ChildProcess

    private static let log = Logger(subsystem: "dev.oddly.anelli", category: "auto-switch")

    private let pidFile: URL
    private let launch: Launch
    private let makeBackoff: () -> RestartBackoff
    private let onEvent: @MainActor (AutoSwitchEvent) -> Void
    private var executable: URL?
    private var loop: Task<Void, Never>?
    private var child: ChildProcess?
    private(set) var launches = 0

    init(
        pidFile: URL,
        makeBackoff: @escaping () -> RestartBackoff = { RestartBackoff() },
        launch: @escaping Launch = AutoSwitchSupervisor.launchCSwap,
        onEvent: @escaping @MainActor (AutoSwitchEvent) -> Void
    ) {
        self.pidFile = pidFile
        self.makeBackoff = makeBackoff
        self.launch = launch
        self.onEvent = onEvent
    }

    static func arguments(dryRun: Bool) -> [String] {
        ["auto", "--json"] + (dryRun ? ["--dry-run"] : [])
    }

    static func launchCSwap(_ executable: URL) throws -> ChildProcess {
        #if DEBUG
        let dryRun = true
        #else
        let dryRun = false
        #endif
        return try ChildProcess(
            executable: executable,
            arguments: arguments(dryRun: dryRun),
            environment: ProcessRunner.toolEnvironment()
        )
    }

    var childIdentifier: Int32? {
        child?.identifier
    }

    func run(_ executable: URL?) {
        guard executable != self.executable else { return }
        stop()
        self.executable = executable
        guard let executable else { return }
        loop = Task { [weak self] in
            await self?.stopLeftover()
            await self?.supervise(executable)
        }
    }

    func stop() {
        executable = nil
        loop?.cancel()
        loop = nil
        if let child {
            child.terminate()
            forget(child)
        }
    }

    private func supervise(_ executable: URL) async {
        var backoff = makeBackoff()
        let clock = ContinuousClock()
        while !Task.isCancelled {
            let started = clock.now
            do {
                let child = try launch(executable)
                launches += 1
                self.child = child
                writeIdentifier(child.identifier)
                for await line in child.lines {
                    if let event = AutoSwitchEvent.parse(line) {
                        onEvent(event)
                    }
                }
                forget(child)
            } catch {
                Self.log.error("Could not start cswap auto: \(error.localizedDescription, privacy: .public)")
            }
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: backoff.delay(afterRunning: started.duration(to: clock.now)))
        }
    }

    private func forget(_ finished: ChildProcess) {
        guard child === finished else { return }
        child = nil
        try? FileManager.default.removeItem(at: pidFile)
    }

    private func writeIdentifier(_ identifier: Int32) {
        try? FileManager.default.createDirectory(at: pidFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("\(identifier)\n".utf8).write(to: pidFile, options: .atomic)
    }

    private func stopLeftover() async {
        defer { try? FileManager.default.removeItem(at: pidFile) }
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8),
              let identifier = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)), identifier > 1 else { return }
        let result = try? await ProcessRunner().run(
            URL(fileURLWithPath: "/bin/ps"),
            arguments: ["-ww", "-o", "command=", "-p", String(identifier)],
            input: nil,
            timeout: .seconds(5)
        )
        let command = result.map { String(decoding: $0.output, as: UTF8.self) } ?? ""
        guard Self.isAutoSwitch(command: command) else { return }
        Self.log.info("Stopping a cswap auto left from an earlier run")
        kill(identifier, SIGTERM)
    }

    static func isAutoSwitch(command: String) -> Bool {
        command.contains("cswap") && command.contains(" auto --json")
    }
}
