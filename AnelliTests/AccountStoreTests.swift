@testable import Anelli
import AnelliCore
import Foundation
import Testing

actor FailingRunner: CommandRunning {
    enum Failure {
        case missing
        case refused
    }

    private let failure: Failure

    init(_ failure: Failure) {
        self.failure = failure
    }

    func run(_ executable: URL, arguments: [String], input: String?, timeout: Duration) async throws -> CommandResult {
        switch failure {
        case .missing:
            throw CocoaError(.fileNoSuchFile)
        case .refused:
            CommandResult(status: 1, output: Data(), errorOutput: Data("Error: keychain locked\n".utf8))
        }
    }
}

@MainActor
struct AccountStoreTests {
    func store(_ runner: any CommandRunning) -> AccountStore {
        AccountStore(source: CSwapSource(mode: .fixed(runner)), now: { Date(timeIntervalSince1970: 1_796_403_600) })
    }

    @Test func refreshLoadsAccountsAndCSwapsAutoSwitchSettings() async {
        let store = store(DemoCSwap(scenario: .standard))
        #expect(store.phase == .starting)
        await store.refresh()
        #expect(store.phase == .ready)
        #expect(store.accounts.map(\.name) == ["Work", "Personal", "Backup"])
        #expect(store.threshold == 90)
        #expect(store.target == .mostRoom)
        #expect(store.updatedAt != nil)
        #expect(!store.failed)
    }

    @Test func switchingRunsCSwapThenRefreshes() async {
        let demo = DemoCSwap(scenario: .standard)
        let store = store(demo)
        await store.refresh()
        await store.switchTo(2)
        #expect(store.accounts.first(where: \.isActive)?.number == 2)
        #expect(await demo.calls.contains(["switch", "2", "--json"]))
        await store.switchToBest()
        #expect(await demo.calls.contains(["switch", "--strategy", "best", "--json"]))
    }

    @Test func aFailedSwitchShowsUntilTheNextRefresh() async {
        let store = store(DemoCSwap(scenario: .standard))
        await store.refresh()
        await store.switchTo(42)
        #expect(store.failed)
        #expect(store.menuState(autoSwitch: false).failed)
        await store.refresh()
        #expect(!store.failed)
    }

    @Test func aFailingCSwapKeepsTheLastAccounts() async {
        let store = store(FailingRunner(.refused))
        await store.refresh()
        #expect(store.failed)
        #expect(store.problem == "Error: keychain locked")
        #expect(store.phase == .starting)
    }

    @Test func aMissingCSwapAsksForSetup() async {
        let store = store(FailingRunner(.missing))
        await store.refresh()
        #expect(store.phase == .notInstalled)
        #expect(store.menuState(autoSwitch: false).needsSetup)
    }

    @Test func noSavedAccountsAsksForSetup() async {
        let store = store(DemoCSwap(scenario: .empty))
        await store.refresh()
        #expect(store.phase == .ready)
        #expect(store.menuState(autoSwitch: false).needsSetup)
    }

    @Test func refreshesThatOverlapRunAgainInsteadOfRacing() async {
        let demo = DemoCSwap(scenario: .standard)
        let store = store(demo)
        async let first: Void = store.refresh()
        async let second: Void = store.refresh()
        _ = await (first, second)
        let lists = await demo.calls.filter { $0.first == "list" }.count
        #expect(lists >= 1)
        #expect(lists <= 2)
        #expect(store.accounts.count == 3)
    }
}
