import AnelliCore
import Foundation
import Observation

@MainActor
@Observable
final class AddAccountFlow {
    enum Step: Equatable {
        case checking
        case ready(SignedInLogin)
        case waitingForSignIn
        case failed(String)
    }

    var isPresented = false
    var name = ""
    var includeInRotation = true
    private(set) var step: Step = .checking
    private(set) var isWorking = false

    @ObservationIgnored private let store: AccountStore
    @ObservationIgnored private let openSignIn: ([String]) -> Void
    @ObservationIgnored private var knownBeforeSignIn: Set<Int>?

    init(store: AccountStore, openSignIn: @escaping ([String]) -> Void) {
        self.store = store
        self.openSignIn = openSignIn
    }

    func begin() async {
        name = ""
        includeInRotation = true
        knownBeforeSignIn = nil
        isPresented = true
        await check()
    }

    func check() async {
        step = .checking
        if let login = await store.signedIn() {
            step = .ready(login)
        } else {
            step = .failed(store.problem ?? InfoLine.unreachable)
        }
    }

    var offersAdd: Bool {
        guard case .ready(.unsaved) = step else { return false }
        return true
    }

    var canAdd: Bool {
        offersAdd && !isWorking
    }

    func add() async {
        isWorking = true
        let added = await store.add(alias: alias, inRotation: includeInRotation)
        isWorking = false
        if added {
            isPresented = false
        } else {
            step = .failed(store.problem ?? InfoLine.unreachable)
        }
    }

    func signInWithAnotherAccount() {
        knownBeforeSignIn = Set(store.accounts.map(\.number))
        openSignIn(["login"] + (alias.map { ["--alias", $0] } ?? []))
        step = .waitingForSignIn
    }

    func appBecameActive() async {
        guard isPresented, let known = knownBeforeSignIn else { return }
        guard await store.adoptAccounts(addedSince: known, inRotation: includeInRotation) else { return }
        knownBeforeSignIn = nil
        isPresented = false
    }

    func cancel() {
        knownBeforeSignIn = nil
        isPresented = false
    }

    private var alias: String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
