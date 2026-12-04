import AnelliCore
import AppKit
import KeyboardShortcuts
import Observation

@MainActor
final class AppController {
    let settings: AppSettings
    let store: AccountStore
    private let options: LaunchOptions
    private let loginItem: LoginItem
    private let updater: Updater
    private var statusItem: StatusItemController?
    private var scheduler: RefreshScheduler?
    private var settingsWindow: SettingsWindowController?
    private var activationObserver: (any NSObjectProtocol)?
    private lazy var addAccountFlow = AddAccountFlow(store: store) { [weak self] arguments in self?.signIn(arguments) }

    init(options: LaunchOptions) {
        self.options = options
        let defaults = options.settingsDefaults()
        let settings = AppSettings(defaults: defaults)
        self.settings = settings
        store = AccountStore(source: options.source { settings.cswapPath })
        loginItem = LoginItem(defaults: defaults)
        updater = Updater()
    }

    func start() {
        if let appearance = options.appearance {
            NSApp.appearance = NSAppearance(named: appearance)
        }
        statusItem = StatusItemController(store: store, settings: settings, handlers: handlers())
        let scheduler = RefreshScheduler { [weak self] in await self?.store.refresh() }
        self.scheduler = scheduler
        followRefreshInterval()
        KeyboardShortcuts.onKeyUp(for: .openMenu) { [weak self] in self?.statusItem?.openMenu() }
        KeyboardShortcuts.onKeyUp(for: .switchToBest) { [weak self] in self?.run { await $0.store.switchToBest() } }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.addAccountFlow.appBecameActive() }
        }
        Task {
            await store.refresh()
            openRequestedWindows()
        }
    }

    private func openRequestedWindows() {
        if options.settingsTab == Self.addAccountRequest {
            addAccount()
        } else if let tab = options.settingsTab.flatMap(SettingsTab.init(rawValue:)) {
            openSettings(tab)
        }
        if options.opensMenu {
            statusItem?.openMenu()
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
            addAccount: { [weak self] in self?.addAccount() },
            openSettings: { [weak self] in self?.openSettings(nil) },
            setUp: { [weak self] in self?.openSettings(.general) }
        )
    }

    private func run(_ work: @escaping @MainActor (AppController) async -> Void) {
        Task { await work(self) }
    }

    private func openSettings(_ tab: SettingsTab?) {
        let controller = settingsWindow ?? SettingsWindowController(context: SettingsContext(
            settings: settings,
            store: store,
            loginItem: loginItem,
            updater: updater,
            addAccount: addAccountFlow,
            actions: SettingsActions(
                chooseCSwap: { [weak self] in self?.chooseCSwap() },
                refreshLogin: { [weak self] number in self?.signIn(["login", String(number)]) }
            )
        ))
        settingsWindow = controller
        controller.show(tab)
    }

    private static let addAccountRequest = "addAccount"

    private func addAccount() {
        openSettings(.accounts)
        run { await $0.addAccountFlow.begin() }
    }

    private func chooseCSwap() {
        let panel = NSOpenPanel()
        panel.message = "Choose the cswap command"
        panel.prompt = "Choose"
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = true
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.cswapPath = url.path
        run { await $0.store.refresh() }
    }

    private func signIn(_ arguments: [String]) {
        run { controller in
            guard let client = await controller.store.source.client() else { return }
            guard client.executable != CSwapSource.demoExecutable else { return }
            try? TerminalLauncher.run(client.executable, arguments: arguments)
        }
    }
}
