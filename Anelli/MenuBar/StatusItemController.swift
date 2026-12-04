import AnelliCore
import AppKit
import Observation

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let store: AccountStore
    private let settings: AppSettings
    private let builder: MenuBuilder
    private let now: @MainActor () -> Date

    init(
        store: AccountStore,
        settings: AppSettings,
        handlers: MenuHandlers,
        appearance: NSAppearance? = nil,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.store = store
        self.settings = settings
        self.now = now
        builder = MenuBuilder(handlers: handlers)
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        menu.minimumWidth = AccountRowView.Metrics.width
        menu.appearance = appearance
        statusItem.menu = menu
        statusItem.button?.imagePosition = .imageLeading
        observe()
    }

    var menuItems: [NSMenuItem] {
        menu.items
    }

    var buttonImage: NSImage? {
        statusItem.button?.image
    }

    func openMenu() {
        statusItem.button?.performClick(nil)
    }

    private func observe() {
        withObservationTracking {
            render()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func render() {
        let state = store.menuState(autoSwitch: settings.autoSwitch)
        builder.apply(MenuPlan.entries(for: state, style: settings.rowStyle, now: now()), to: menu)
        renderButton(state)
    }

    private func renderButton(_ state: MenuState) {
        guard let button = statusItem.button else { return }
        let icon = MenuBarIcon.make(for: state, options: settings.meterOptions)
        button.image = MenuBarIconRenderer.image(for: icon)
        if case let .meter(display) = icon, let name = display.name {
            button.title = name
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
        }
        button.setAccessibilityLabel("Anelli")
        button.setAccessibilityValue(MenuBarIcon.spoken(for: state, source: settings.meterSource))
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        render()
        Task { await store.refresh() }
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        for candidate in menu.items {
            (candidate.view as? AccountRowView)?.show(highlighted: candidate === item)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        for candidate in menu.items {
            (candidate.view as? AccountRowView)?.show(highlighted: false)
        }
    }
}
