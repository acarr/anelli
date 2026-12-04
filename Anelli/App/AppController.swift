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
    private let notifier: Notifier
    private var usageWatch = UsageWatch()
    private var exhaustionReported = false
    private var statusItem: StatusItemController?
    private var scheduler: RefreshScheduler?
    private var settingsWindow: SettingsWindowController?
    private var setupWindow: SetupWindowController?
    private var activationObserver: (any NSObjectProtocol)?
    private lazy var supervisor = AutoSwitchSupervisor(pidFile: Self.pidFile) { [weak self] event in self?.handle(event) }
    private lazy var addAccountFlow = AddAccountFlow(store: store) { [weak self] arguments in self?.signIn(arguments) }
    private lazy var setupAddAccount = AddAccountFlow(store: store) { [weak self] arguments in self?.signIn(arguments) }

    init(options: LaunchOptions) {
        self.options = options
        let defaults = options.settingsDefaults()
        let settings = AppSettings(defaults: defaults)
        self.settings = settings
        store = AccountStore(source: options.source { settings.cswapPath })
        loginItem = LoginItem(defaults: defaults)
        updater = Updater()
        notifier = Notifier(isEnabled: options.demo == nil)
    }

    func stop() {
        supervisor.stop()
    }

    func start() {
        let appearance = options.appearance.flatMap(NSAppearance.init(named:))
        NSApp.appearance = appearance
        statusItem = StatusItemController(store: store, settings: settings, handlers: handlers(), appearance: appearance)
        let scheduler = RefreshScheduler { [weak self] in await self?.store.refresh() }
        self.scheduler = scheduler
        followRefreshInterval()
        followAutoSwitch()
        followUsage()
        KeyboardShortcuts.onKeyUp(for: .openMenu) { [weak self] in self?.statusItem?.openMenu() }
        KeyboardShortcuts.onKeyUp(for: .switchToBest) { [weak self] in self?.run { await $0.store.switchToBest() } }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.appBecameActive() }
        }
        Task {
            await store.refresh()
            openRequestedWindows()
            await writeRequestedSnapshot()
        }
    }

    private func appBecameActive() async {
        await addAccountFlow.appBecameActive()
        await setupAddAccount.appBecameActive()
        if let setupWindow, setupWindow.window?.isVisible == true {
            await setupWindow.model.check()
        }
    }

    private func openRequestedWindows() {
        if options.settingsTab == Self.addAccountRequest {
            addAccount()
        } else if let tab = options.settingsTab.flatMap(SettingsTab.init(rawValue:)) {
            openSettings(tab)
        } else if options.opensSetup || store.menuState(autoSwitch: settings.autoSwitch).needsSetup {
            openSetup()
        }
        if options.opensMenu {
            statusItem?.openMenu()
        }
    }

    private func writeRequestedSnapshot() async {
        #if DEBUG
        guard let path = options.snapshotPath else { return }
        try? await Task.sleep(for: .seconds(1.5))
        let window = setupWindow?.window?.isVisible == true ? setupWindow?.window : NSApp.keyWindow ?? settingsWindow?.window
        let target = window?.attachedSheet ?? window
        if let target {
            try? WindowSnapshot.write(target, to: URL(fileURLWithPath: path))
        }
        exit(0)
        #endif
    }

    private func followRefreshInterval() {
        withObservationTracking {
            scheduler?.schedule(settings.refreshInterval)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followRefreshInterval() }
        }
    }

    private func followAutoSwitch() {
        withObservationTracking {
            let wanted = settings.autoSwitch && store.phase == .ready
            run { controller in
                let executable = wanted ? await controller.autoSwitchExecutable() : nil
                controller.supervisor.run(executable)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.followAutoSwitch() }
        }
    }

    private func autoSwitchExecutable() async -> URL? {
        guard let client = await store.source.client(), client.executable != CSwapSource.demoExecutable else { return nil }
        return client.executable
    }

    private func followUsage() {
        withObservationTracking {
            _ = store.updatedAt
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.checkUsage()
                self?.followUsage()
            }
        }
    }

    private func checkUsage() {
        let accounts = store.accounts
        let nearLimit = usageWatch.nearLimitAlerts(for: accounts, warnAt: settings.warnAt, now: Date())
        let resets = usageWatch.resetAlerts(for: accounts, warnAt: settings.warnAt)
        notifier.post((settings.notifyNearLimit ? nearLimit : []) + (settings.notifyReset ? resets : []))
    }

    private func handle(_ event: AutoSwitchEvent) {
        switch event {
        case let .switched(from, to):
            exhaustionReported = false
            if settings.notifySwitch {
                notifier.post([.switched(from: from, to: to, accounts: store.accounts)])
            }
            run { await $0.store.refresh() }
        case .allExhausted:
            guard !exhaustionReported else { return }
            exhaustionReported = true
            if settings.notifySwitch {
                notifier.post([.allExhausted])
            }
        case .quarantined:
            run { await $0.store.refresh() }
        case .failed, .other:
            break
        }
    }

    private static var pidFile: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: Bundle.main.bundleIdentifier ?? "Anelli").appending(path: "cswap-auto.pid")
    }

    private func handlers() -> MenuHandlers {
        MenuHandlers(
            switchTo: { [weak self] number in self?.run { await $0.store.switchTo(number) } },
            switchToBest: { [weak self] in self?.run { await $0.store.switchToBest() } },
            toggleAutoSwitch: { [weak self] in self?.settings.autoSwitch.toggle() },
            addAccount: { [weak self] in self?.addAccount() },
            openSettings: { [weak self] in self?.openSettings(nil) },
            setUp: { [weak self] in self?.openSetup() }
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

    private func openSetup() {
        let controller = setupWindow ?? SetupWindowController(
            model: SetupModel(
                store: store,
                addAccount: setupAddAccount,
                environment: options.demo == nil ? SystemSetup() : DemoSetup()
            ),
            finish: { [weak self] in self?.finishSetup() }
        )
        setupWindow = controller
        controller.show()
    }

    private func finishSetup() {
        setupWindow?.close()
        statusItem?.openMenu()
    }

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
