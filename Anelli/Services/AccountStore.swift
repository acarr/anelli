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

    private func perform(_ action: (CSwapClient) async throws -> Void) async {
        guard let client = await source.client() else {
            markNotInstalled()
            return
        }
        do {
            try await action(client)
        } catch {
            actionFailed = true
            keepActionFailure = true
            problem = Self.message(for: error)
        }
        await refresh()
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
