@testable import Anelli
import AnelliCore
import Foundation
import Testing

@MainActor
final class EventLog {
    var events: [AutoSwitchEvent] = []
}

@MainActor
struct AutoSwitchSupervisorTests {
    struct FakeCSwap {
        let executable: URL
        let pidFile: URL
    }

    func fakeCSwap(_ body: String) throws -> FakeCSwap {
        let folder = FileManager.default.temporaryDirectory.appending(path: "anelli-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let script = folder.appending(path: "cswap")
        try "#!/bin/sh\n\(body)\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return FakeCSwap(executable: script, pidFile: folder.appending(path: "cswap-auto.pid"))
    }

    func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0 ..< 1500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    func isAlive(_ identifier: Int32) -> Bool {
        kill(identifier, 0) == 0
    }

    func start(_ fake: FakeCSwap) throws -> Process {
        let process = Process()
        process.executableURL = fake.executable
        process.arguments = ["auto", "--json"]
        try process.run()
        return process
    }

    @Test func debugBuildsNeverSwitchForReal() {
        #expect(AutoSwitchSupervisor.arguments(dryRun: true) == ["auto", "--json", "--dry-run"])
        #expect(AutoSwitchSupervisor.arguments(dryRun: false) == ["auto", "--json"])
    }

    @Test func forwardsEventsAndStopsTheChild() async throws {
        let fake = try fakeCSwap("""
            echo '{"schemaVersion":1,"event":"switch","from":{"number":1},"to":{"number":2},"dryRun":false}'
            exec sleep 30
            """)
        let log = EventLog()
        let supervisor = AutoSwitchSupervisor(pidFile: fake.pidFile) { log.events.append($0) }
        supervisor.run(fake.executable)
        try await waitUntil { !log.events.isEmpty }
        #expect(log.events == [.switched(from: AccountReference(number: 1, email: nil), to: AccountReference(number: 2, email: nil))])
        let child = try #require(supervisor.childIdentifier)
        #expect(try String(contentsOf: fake.pidFile, encoding: .utf8) == "\(child)\n")
        supervisor.stop()
        try await waitUntil { !isAlive(child) }
        #expect(!FileManager.default.fileExists(atPath: fake.pidFile.path))
    }

    @Test func restartsAfterACrash() async throws {
        let fake = try fakeCSwap("exit 1")
        let supervisor = AutoSwitchSupervisor(
            pidFile: fake.pidFile,
            makeBackoff: { RestartBackoff(first: .milliseconds(10), longest: .milliseconds(20)) },
            onEvent: { _ in }
        )
        supervisor.run(fake.executable)
        try await waitUntil { supervisor.launches >= 3 }
        supervisor.stop()
    }

    @Test func stopsAnAutoSwitchLeftFromAnEarlierRun() async throws {
        let fake = try fakeCSwap("sleep 30")
        let leftover = try start(fake)
        try Data("\(leftover.processIdentifier)\n".utf8).write(to: fake.pidFile)
        let supervisor = AutoSwitchSupervisor(pidFile: fake.pidFile) { _ in }
        supervisor.run(fake.executable)
        try await waitUntil { supervisor.launches == 1 }
        try await waitUntil { !leftover.isRunning }
        supervisor.stop()
    }

    @Test func leavesOtherProcessesAlone() async throws {
        let fake = try fakeCSwap("sleep 30")
        let bystander = Process()
        bystander.executableURL = URL(fileURLWithPath: "/bin/sleep")
        bystander.arguments = ["30"]
        try bystander.run()
        try Data("\(bystander.processIdentifier)\n".utf8).write(to: fake.pidFile)
        let supervisor = AutoSwitchSupervisor(pidFile: fake.pidFile) { _ in }
        supervisor.run(fake.executable)
        try await waitUntil { supervisor.launches == 1 }
        #expect(bystander.isRunning)
        supervisor.stop()
        bystander.terminate()
    }

    @Test func recognisesOnlyCSwapAuto() {
        #expect(AutoSwitchSupervisor.isAutoSwitch(command: "/usr/bin/python3 /Users/me/.local/bin/cswap auto --json --dry-run"))
        #expect(!AutoSwitchSupervisor.isAutoSwitch(command: "/bin/sleep 30"))
        #expect(!AutoSwitchSupervisor.isAutoSwitch(command: "cswap list --json"))
    }
}
