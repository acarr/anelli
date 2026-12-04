import AnelliCore
import AppKit
import Observation

@MainActor
final class AppController {
    let settings: AppSettings
    let store: AccountStore
    private let options: LaunchOptions
    private var statusItem: StatusItemController?
    private var scheduler: RefreshScheduler?

    init(options: LaunchOptions) {
        self.options = options
        let settings = AppSettings(defaults: options.settingsDefaults())
        self.settings = settings
        store = AccountStore(source: options.source { settings.cswapPath })
    }

    func start() {
        if let appearance = options.appearance {
            NSApp.appearance = NSAppearance(named: appearance)
        }
        statusItem = StatusItemController(store: store, settings: settings, handlers: handlers())
        let scheduler = RefreshScheduler { [weak self] in await self?.store.refresh() }
        self.scheduler = scheduler
        followRefreshInterval()
        Task {
            await store.refresh()
            if options.opensMenu {
                statusItem?.openMenu()
            }
        }
    }

    private func followRefreshInterval() {
        withObservationTracking {
            scheduler?.schedule(settings.refreshInterval)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followRefreshInterval() }
        }
    }

    private func handlers() -> MenuHandlers {
        MenuHandlers(
            switchTo: { [weak self] number in self?.run { await $0.store.switchTo(number) } },
            switchToBest: { [weak self] in self?.run { await $0.store.switchToBest() } },
            toggleAutoSwitch: { [weak self] in self?.settings.autoSwitch.toggle() },
            addAccount: { [weak self] in self?.openSettings() },
            openSettings: { [weak self] in self?.openSettings() },
            setUp: { [weak self] in self?.openSettings() }
        )
    }

    private func run(_ work: @escaping @MainActor (AppController) async -> Void) {
        Task { await work(self) }
    }

    private func openSettings() {
        NSApp.activate()
    }
}
