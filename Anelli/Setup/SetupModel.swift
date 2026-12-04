import AnelliCore
import Foundation
import Observation

@MainActor
@Observable
final class SetupModel {
    private(set) var claudeCode: ClaudeCodeCheck = .checking
    private(set) var cswap: CSwapCheck = .checking

    @ObservationIgnored let store: AccountStore
    @ObservationIgnored let addAccount: AddAccountFlow
    @ObservationIgnored private let environment: any SetupEnvironment

    init(store: AccountStore, addAccount: AddAccountFlow, environment: any SetupEnvironment) {
        self.store = store
        self.addAccount = addAccount
        self.environment = environment
    }

    var checklist: SetupChecklist {
        SetupChecklist(claudeCode: claudeCode, cswap: cswap, hasAccount: !store.accounts.isEmpty)
    }

    func check() async {
        claudeCode = await environment.claudeCode()
        if case .installing = cswap {
            return
        }
        await store.refresh()
        cswap = store.phase == .notInstalled ? .missing(await environment.installer()) : .installed
    }

    func install() async {
        guard case let .missing(installer?) = cswap else { return }
        cswap = .installing(installer)
        if let problem = await environment.install(installer) {
            cswap = .failed(problem)
            return
        }
        store.source.forget()
        cswap = .checking
        await check()
    }

    func retry() async {
        cswap = .checking
        await check()
    }

    func saveFirstAccount() async {
        await addAccount.begin()
    }
}
