import AnelliCore
import Foundation
import Observation

@MainActor
@Observable
final class AccountStore {
    private(set) var accounts: [Account] = []
    private(set) var phase: MenuState.Phase = .starting
    private(set) var updatedAt: Date?
    private(set) var threshold = AutoSwitchThreshold.standard
    private(set) var target: SwitchTarget = .mostRoom
    private(set) var problem: String?
    private var refreshFailed = false
    private var actionFailed = false

    @ObservationIgnored let source: CSwapSource
    @ObservationIgnored private let now: @MainActor () -> Date
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pendingRefresh = false
    @ObservationIgnored private var keepActionFailure = false
    @ObservationIgnored private var configLoaded = false

    init(source: CSwapSource, now: @escaping @MainActor () -> Date = { Date() }) {
        self.source = source
        self.now = now
    }

    var failed: Bool {
        refreshFailed || actionFailed
    }

    func menuState(autoSwitch: Bool) -> MenuState {
        MenuState(
            phase: phase,
            accounts: accounts,
            failed: failed,
            updatedAt: updatedAt,
            autoSwitch: autoSwitch,
            threshold: threshold,
            target: target
        )
    }

    func refresh() async {
        pendingRefresh = true
        if let refreshTask {
            await refreshTask.value
            return
        }
        let task = Task { await drainRefreshes() }
        refreshTask = task
        await task.value
    }

    func switchTo(_ number: Int) async {
        await perform { _ = try await $0.switchTo(number) }
    }

    func switchToBest() async {
        await perform { _ = try await $0.switchToBest() }
    }

    @discardableResult
    func rename(_ number: Int, to name: String?) async -> Bool {
        await perform { try await $0.rename(number, to: name) }
    }

    func setRotation(_ number: Int, included: Bool) async {
        await perform { try await $0.setRotation(number, included: included) }
    }

    func remove(_ number: Int) async {
        await perform { try await $0.remove(number) }
    }

    func signedIn() async -> SignedInLogin? {
        guard let client = await source.client() else {
            markNotInstalled()
            return nil
        }
        do {
            return SignedInLogin(status: try await client.status(), accounts: accounts)
        } catch {
            problem = Self.message(for: error)
            return nil
        }
    }

    @discardableResult
    func add(alias: String?, inRotation: Bool) async -> Bool {
        await perform { client in
            let before = Set(try await client.list().accounts.map(\.number))
            try await client.add(alias: alias)
            guard !inRotation else { return }
            let added = try await client.list().accounts.map(\.number).filter { !before.contains($0) }
            for number in added {
                try await client.setRotation(number, included: false)
            }
        }
    }

    func adoptAccounts(addedSince known: Set<Int>, inRotation: Bool) async -> Bool {
        await refresh()
        let added = accounts.map(\.number).filter { !known.contains($0) }
        guard !added.isEmpty else { return false }
        if !inRotation {
            await perform { client in
                for number in added {
                    try await client.setRotation(number, included: false)
                }
            }
        }
        return true
    }

    func setThreshold(_ percent: Int) async {
        threshold = percent
        await perform { try await $0.setConfig("autoswitch.threshold", to: String(percent)) }
    }

    func setTarget(_ target: SwitchTarget) async {
        self.target = target
        await perform { try await $0.setConfig("autoswitch.strategy", to: target.rawValue) }
    }

    func reloadConfig() async {
        configLoaded = false
        await refresh()
    }

    private func drainRefreshes() async {
        while pendingRefresh {
            pendingRefresh = false
            await loadOnce()
        }
        refreshTask = nil
    }

    private func loadOnce() async {
        guard let client = await source.client() else {
            markNotInstalled()
            return
        }
        do {
            accounts = try await client.accounts()
            updatedAt = now()
            phase = .ready
            refreshFailed = false
            if keepActionFailure {
                keepActionFailure = false
            } else {
                actionFailed = false
            }
            problem = actionFailed ? problem : nil
        } catch CSwapError.notInstalled {
            source.forget()
            markNotInstalled()
            return
        } catch {
            refreshFailed = true
            problem = Self.message(for: error)
            return
        }
        if !configLoaded {
            await loadConfig(client)
        }
    }

    private func loadConfig(_ client: CSwapClient) async {
        guard let config = try? await client.config() else { return }
        configLoaded = true
        if let value = config.value(for: "autoswitch.threshold")?.number {
            threshold = AutoSwitchThreshold.clamped(value)
        }
        if let value = config.value(for: "autoswitch.strategy")?.text, let strategy = SwitchTarget(rawValue: value) {
            target = strategy
        }
    }

    @discardableResult
    private func perform(_ action: (CSwapClient) async throws -> Void) async -> Bool {
        guard let client = await source.client() else {
            markNotInstalled()
            return false
        }
        var succeeded = true
        do {
            try await action(client)
        } catch {
            succeeded = false
            actionFailed = true
            keepActionFailure = true
            problem = Self.message(for: error)
        }
        await refresh()
        return succeeded
    }

    private func markNotInstalled() {
        phase = .notInstalled
        accounts = []
        refreshFailed = false
        problem = CSwapError.notInstalled.message
    }

    private static func message(for error: any Error) -> String {
        (error as? CSwapError)?.message ?? error.localizedDescription
    }
}
