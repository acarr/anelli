@testable import Anelli
import AnelliCore
import Foundation
import Testing

@MainActor
final class FakeSetup: SetupEnvironment {
    var claude: ClaudeCodeCheck = .signedIn(email: "new@example.com")
    var available: Installer? = .uvTool(URL(fileURLWithPath: "/opt/homebrew/bin/uv"))
    var problem: String?
    private(set) var installs: [Installer] = []

    func claudeCode() async -> ClaudeCodeCheck {
        claude
    }

    func installer() async -> Installer? {
        available
    }

    func install(_ installer: Installer) async -> String? {
        installs.append(installer)
        return problem
    }
}

actor MissingCSwap: CommandRunning {
    func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async throws -> CommandResult {
        throw CocoaError(.fileNoSuchFile)
    }
}

@MainActor
struct SetupModelTests {
    func model(_ runner: any CommandRunning, _ environment: FakeSetup) -> SetupModel {
        let store = AccountStore(source: CSwapSource(mode: .fixed(runner)))
        return SetupModel(store: store, addAccount: AddAccountFlow(store: store) { _ in }, environment: environment)
    }

    @Test func aMissingCSwapOffersTheInstaller() async {
        let environment = FakeSetup()
        let model = model(MissingCSwap(), environment)
        await model.check()
        #expect(model.cswap == .missing(environment.available))
        #expect(model.checklist.mark(.cswap) == .current)
    }

    @Test func aFailedInstallSaysWhy() async {
        let environment = FakeSetup()
        environment.problem = "error: network unreachable"
        let model = model(MissingCSwap(), environment)
        await model.check()
        await model.install()
        #expect(environment.installs == [environment.available].compactMap(\.self))
        #expect(model.cswap == .failed("error: network unreachable"))
    }

    @Test func savingTheFirstAccountFinishesSetup() async {
        let model = model(DemoCSwap(scenario: .empty), FakeSetup())
        await model.check()
        #expect(model.checklist.mark(.account) == .current)
        #expect(!model.checklist.canContinue)
        await model.saveFirstAccount()
        #expect(model.addAccount.canAdd)
        await model.addAccount.add()
        #expect(model.checklist.canContinue)
    }
}
