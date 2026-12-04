import AppKit
import SwiftUI

enum SettingsTab: String, CaseIterable {
    case general
    case menuBar
    case accounts
    case autoSwitch

    var title: String {
        switch self {
        case .general: "General"
        case .menuBar: "Menu Bar"
        case .accounts: "Accounts"
        case .autoSwitch: "Auto-Switch"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .menuBar: "menubar.rectangle"
        case .accounts: "person.2"
        case .autoSwitch: "arrow.triangle.2.circlepath"
        }
    }
}

@MainActor
struct SettingsContext {
    let settings: AppSettings
    let store: AccountStore
    let loginItem: LoginItem
    let updater: Updater
    let addAccount: AddAccountFlow
    let actions: SettingsActions
}

@MainActor
struct SettingsActions {
    var chooseCSwap: () -> Void
    var refreshLogin: (Int) -> Void
}

@MainActor
final class SettingsWindowController: NSWindowController {
    static let width: CGFloat = 620

    private let tabs = NSTabViewController()

    init(context: SettingsContext) {
        tabs.tabStyle = .toolbar
        tabs.transitionOptions = [.allowUserInteraction]
        for tab in SettingsTab.allCases {
            let item = NSTabViewItem(viewController: Self.pane(for: tab, context: context))
            item.label = tab.title
            item.identifier = tab.rawValue
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("settings")
        super.init(window: window)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    var selectedTab: SettingsTab? {
        let index = tabs.selectedTabViewItemIndex
        guard tabs.tabViewItems.indices.contains(index) else { return nil }
        return (tabs.tabViewItems[index].identifier as? String).flatMap(SettingsTab.init(rawValue:))
    }

    func show(_ tab: SettingsTab?) {
        if let tab, let index = tabs.tabViewItems.firstIndex(where: { $0.identifier as? String == tab.rawValue }) {
            tabs.selectedTabViewItemIndex = index
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private static func pane(for tab: SettingsTab, context: SettingsContext) -> NSViewController {
        let root: AnyView = switch tab {
        case .general:
            AnyView(GeneralPane(
                settings: context.settings,
                store: context.store,
                loginItem: context.loginItem,
                updater: context.updater,
                chooseCSwap: context.actions.chooseCSwap
            ))
        case .menuBar:
            AnyView(MenuBarPane(settings: context.settings, store: context.store))
        case .accounts:
            AnyView(AccountsPane(
                store: context.store,
                addAccount: context.addAccount,
                refreshLogin: context.actions.refreshLogin
            ))
        case .autoSwitch:
            AnyView(AutoSwitchPane(settings: context.settings, store: context.store))
        }
        let host = NSHostingController(rootView: root.frame(width: width).fixedSize(horizontal: false, vertical: true))
        host.sizingOptions = [.preferredContentSize]
        host.title = tab.title
        return host
    }
}
