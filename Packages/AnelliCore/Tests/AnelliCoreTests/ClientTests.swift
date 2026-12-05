@testable import AnelliCore
import Foundation
import Testing

struct ClientTests {
    let executable = URL(fileURLWithPath: "/usr/local/bin/cswap")

    @Test func listReadsAccounts() async throws {
        let client = try CSwapClient(executable: executable, runner: RecordingRunner(fixture: "list-mixed.json"))
        let accounts = try await client.accounts()
        #expect(accounts.count == 6)
    }

    @Test func errorEnvelopeBecomesAMessage() async throws {
        let client = try CSwapClient(executable: executable, runner: RecordingRunner(fixture: "error.json", status: 1))
        await #expect(throws: CSwapError.failed("Account-9 does not exist")) {
            _ = try await client.switchTo(9)
        }
    }

    @Test func nonJSONFailureUsesTheLastErrorLine() async throws {
        let result = CommandResult(status: 2, output: Data(), errorOutput: Data("Traceback\nAccountNotFoundError: gone\n".utf8))
        let client = CSwapClient(executable: executable, runner: RecordingRunner(result: result))
        await #expect(throws: CSwapError.failed("AccountNotFoundError: gone")) {
            try await client.remove(3)
        }
    }

    @Test func claudeSwapErrorLinesReadAsSentences() async throws {
        let line = "Error: alias 'a@b' may only contain letters, digits, '-', '_', and '.'\n"
        let result = CommandResult(status: 1, output: Data(), errorOutput: Data(line.utf8))
        let client = CSwapClient(executable: executable, runner: RecordingRunner(result: result))
        await #expect(throws: CSwapError.failed("Alias 'a@b' may only contain letters, digits, '-', '_', and '.'")) {
            try await client.rename(1, to: "a@b")
        }
    }

    @Test func timeoutIsReported() async throws {
        let result = CommandResult(status: 15, output: Data(), timedOut: true)
        let client = CSwapClient(executable: executable, runner: RecordingRunner(result: result))
        await #expect(throws: CSwapError.timedOut) {
            _ = try await client.list()
        }
    }

    @Test func garbageIsUnreadable() async throws {
        let client = CSwapClient(executable: executable, runner: RecordingRunner(result: CommandResult(status: 0, output: Data("hello".utf8))))
        await #expect(throws: CSwapError.self) {
            _ = try await client.status()
        }
    }

    @Test func commandsSendTheRightArguments() async throws {
        let runner = RecordingRunner()
        let client = CSwapClient(executable: executable, runner: runner)
        try await client.remove(3)
        try await client.setRotation(2, included: false)
        try await client.setRotation(2, included: true)
        try await client.rename(1, to: " Work ")
        try await client.rename(1, to: "")
        try await client.add(alias: "Dev")
        try await client.add(alias: nil)
        try await client.setConfig("autoswitch.threshold", to: "80")
        let calls = await runner.calls
        #expect(calls == [
            RecordingRunner.Call(arguments: ["remove", "3"], input: "y\n"),
            RecordingRunner.Call(arguments: ["disable", "2"], input: nil),
            RecordingRunner.Call(arguments: ["enable", "2"], input: nil),
            RecordingRunner.Call(arguments: ["alias", "1", "Work"], input: nil),
            RecordingRunner.Call(arguments: ["alias", "1", "--unset"], input: nil),
            RecordingRunner.Call(arguments: ["add", "--alias", "Dev"], input: nil),
            RecordingRunner.Call(arguments: ["add"], input: nil),
            RecordingRunner.Call(arguments: ["config", "set", "autoswitch.threshold", "80"], input: nil),
        ])
    }

    @Test func switchesGoThroughJSON() async throws {
        let runner = try RecordingRunner(fixture: "switch.json")
        let client = CSwapClient(executable: executable, runner: runner)
        let result = try await client.switchTo(2)
        #expect(result.switched)
        #expect(result.to?.number == 2)
        _ = try await client.switchToBest()
        let calls = await runner.calls.map(\.arguments)
        #expect(calls == [["switch", "2", "--json"], ["switch", "--strategy", "best", "--json"]])
    }
}

struct DemoCSwapTests {
    let executable = URL(fileURLWithPath: "/demo/cswap")

    @Test func demoBehavesLikeCSwap() async throws {
        let demo = DemoCSwap(now: { Clock.now })
        let client = CSwapClient(executable: executable, runner: demo)
        var accounts = try await client.accounts()
        #expect(accounts.map(\.name) == ["Work", "Personal", "Backup"])
        #expect(accounts[0].isActive)
        #expect(accounts[0].session == nil)

        _ = try await client.switchTo(2)
        try await client.setRotation(3, included: false)
        try await client.rename(2, to: "Home")
        accounts = try await client.accounts()
        #expect(accounts[1].isActive)
        #expect(accounts[1].name == "home")
        #expect(!accounts[2].inRotation)

        _ = try await client.switchToBest()
        #expect(try await client.status().active?.number == 2)

        try await client.remove(3)
        await #expect(throws: CSwapError.self) {
            try await client.add(alias: "Spare")
        }
        accounts = try await client.accounts()
        #expect(accounts.map(\.name) == ["Work", "home"])

        try await client.setConfig("autoswitch.threshold", to: "80")
        #expect(try await client.config().value(for: "autoswitch.threshold")?.number == 80)
    }

    @Test func demoWeeksCarryAnEvenSpreadFromTheSecondDay() async throws {
        let accounts = try await CSwapClient(executable: executable, runner: DemoCSwap(now: { Clock.now })).accounts()
        #expect(accounts.map { $0.limits.map(\.evenPercent) } == [[42.9, 42.9], [71.4, nil], [14.3, nil]])
    }

    @Test func demoScenarios() async throws {
        let near = CSwapClient(executable: executable, runner: DemoCSwap(scenario: .nearLimit, now: { Clock.now }))
        let active = try #require(try await near.accounts().first { $0.isActive })
        #expect(active.closest?.usedPercent == 88)
        let empty = CSwapClient(executable: executable, runner: DemoCSwap(scenario: .empty))
        #expect(try await empty.accounts().isEmpty)
        #expect(try await empty.status().active?.managed == false)
        try await empty.add(alias: "First")
        #expect(try await empty.accounts().map(\.name) == ["First"])
        #expect(try await empty.status().active?.managed == true)
        let expired = CSwapClient(executable: executable, runner: DemoCSwap(scenario: .signInAgain))
        #expect(try await expired.accounts().last?.health == .signInAgain)
    }

    @Test func demoRefusesNamesClaudeSwapRefuses() async throws {
        let client = CSwapClient(executable: executable, runner: DemoCSwap(now: { Clock.now }))
        await #expect(throws: CSwapError.failed("Alias 'me@work' may only contain letters, digits, '-', '_', and '.'")) {
            try await client.rename(1, to: "me@work")
        }
        try await client.rename(1, to: nil)
        #expect(try await client.accounts().first?.name == "work@example.com")
    }

    @Test func demoRejectsUnknownAccounts() async throws {
        let client = CSwapClient(executable: executable, runner: DemoCSwap())
        await #expect(throws: CSwapError.self) {
            _ = try await client.switchTo(42)
        }
    }
}

struct ProcessRunnerTests {
    let shell = URL(fileURLWithPath: "/bin/sh")

    @Test func capturesOutputErrorsAndExitCode() async throws {
        let result = try await ProcessRunner().run(shell, arguments: ["-c", "echo out; echo err >&2; exit 3"], input: nil, timeout: .seconds(5))
        #expect(String(decoding: result.output, as: UTF8.self) == "out\n")
        #expect(result.errorText == "err")
        #expect(result.status == 3)
        #expect(!result.timedOut)
    }

    @Test func passesInput() async throws {
        let result = try await ProcessRunner().run(URL(fileURLWithPath: "/bin/cat"), arguments: [], input: "y\n", timeout: .seconds(5))
        #expect(String(decoding: result.output, as: UTF8.self) == "y\n")
    }

    @Test func stopsAHungCommand() async throws {
        let started = Date()
        let result = try await ProcessRunner().run(shell, arguments: ["-c", "exec sleep 30"], input: nil, timeout: .milliseconds(300))
        #expect(result.timedOut)
        #expect(Date().timeIntervalSince(started) < 10)
    }

    @Test func largeOutputDoesNotDeadlock() async throws {
        let result = try await ProcessRunner().run(shell, arguments: ["-c", "head -c 300000 /dev/zero"], input: nil, timeout: .seconds(10))
        #expect(result.output.count == 300_000)
    }

    @Test func missingExecutableThrows() async {
        await #expect(throws: (any Error).self) {
            _ = try await ProcessRunner().run(URL(fileURLWithPath: "/nope/cswap"), arguments: [], input: nil, timeout: .seconds(1))
        }
    }

    @Test func toolEnvironmentAddsTheUsualFolders() {
        let environment = ProcessRunner.toolEnvironment(base: ["PATH": "/usr/bin:/custom"], home: "/Users/test")
        let path = environment["PATH"] ?? ""
        #expect(path.hasPrefix("/Users/test/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin"))
        #expect(path.hasSuffix(":/custom"))
        #expect(environment["NO_COLOR"] == "1")
    }
}

struct ToolLocatorTests {
    @Test func customPathComesFirstThenTheUsualPlaces() {
        let locator = ToolLocator(tool: "cswap", home: "/Users/test", isExecutable: { _ in false }, shellLookup: { _ in nil })
        #expect(locator.candidates(customPath: "/custom/cswap") == [
            "/custom/cswap",
            "/Users/test/.local/bin/cswap",
            "/opt/homebrew/bin/cswap",
            "/usr/local/bin/cswap",
        ])
    }

    @Test func picksTheFirstExecutable() async {
        let locator = ToolLocator(tool: "cswap", home: "/Users/test", isExecutable: { $0 == "/opt/homebrew/bin/cswap" }, shellLookup: { _ in nil })
        #expect(await locator.locate()?.path == "/opt/homebrew/bin/cswap")
    }

    @Test func fallsBackToTheLoginShell() async {
        let locator = ToolLocator(tool: "cswap", isExecutable: { $0 == "/elsewhere/cswap" }, shellLookup: { _ in "/elsewhere/cswap" })
        #expect(await locator.locate()?.path == "/elsewhere/cswap")
        let relative = ToolLocator(tool: "cswap", isExecutable: { _ in true }, shellLookup: { _ in "cswap" })
        #expect(relative.candidates(customPath: nil).count == 3)
    }

    @Test func nothingFoundIsNil() async {
        let locator = ToolLocator(tool: "cswap", isExecutable: { _ in false }, shellLookup: { _ in "/somewhere/cswap" })
        #expect(await locator.locate() == nil)
    }
}
