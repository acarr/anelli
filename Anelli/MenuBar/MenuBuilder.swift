import AnelliCore
import AppKit

@MainActor
struct MenuHandlers {
    var switchTo: (Int) -> Void
    var switchToBest: () -> Void
    var toggleAutoSwitch: () -> Void
    var addAccount: () -> Void
    var openSettings: () -> Void
    var setUp: () -> Void
}

@MainActor
final class MenuBuilder: NSObject {
    private let handlers: MenuHandlers
    private var shape: [String] = []
    private var labelWidth = AccountRowView.Metrics.labelWidth

    init(handlers: MenuHandlers) {
        self.handlers = handlers
    }

    func apply(_ entries: [MenuEntry], to menu: NSMenu) {
        labelWidth = AccountRowView.labelWidth(for: entries.compactMap(\.row))
        let newShape = entries.map(\.shapeKey)
        if newShape == shape, menu.items.count == entries.count {
            for (item, entry) in zip(menu.items, entries) {
                update(item, with: entry)
            }
            return
        }
        menu.removeAllItems()
        for entry in entries {
            let item = makeItem(entry)
            update(item, with: entry)
            menu.addItem(item)
        }
        shape = newShape
    }

    private func makeItem(_ entry: MenuEntry) -> NSMenuItem {
        switch entry {
        case let .header(title):
            return NSMenuItem.sectionHeader(title: title)
        case let .account(row):
            let item = NSMenuItem()
            item.view = AccountRowView(content: row) { [weak self] number in self?.handlers.switchTo(number) }
            return item
        case .info:
            let item = NSMenuItem()
            item.isEnabled = false
            return item
        case .separator:
            return .separator()
        case .switchToBest:
            return action("Switch to Best Account", #selector(chooseBest))
        case .autoSwitch:
            return action("Auto-Switch", #selector(toggleAutoSwitch))
        case .addAccount:
            return action("Add Account…", #selector(addAccount))
        case .settings:
            return action("Settings…", #selector(openSettings), key: ",")
        case .setUp:
            return action("Set Up claude-swap…", #selector(setUp))
        case .quit:
            let item = NSMenuItem(title: "Quit Anelli", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.target = NSApp
            return item
        }
    }

    private func update(_ item: NSMenuItem, with entry: MenuEntry) {
        switch entry {
        case let .account(row):
            if let view = item.view as? AccountRowView {
                view.content = row
                view.labelWidth = labelWidth
            }
            item.title = row.name
        case let .info(text):
            item.attributedTitle = NSAttributedString(
                string: text,
                attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
            )
        case let .switchToBest(isEnabled):
            item.isEnabled = isEnabled
        case let .autoSwitch(threshold, isOn):
            item.title = "Auto-Switch at \(threshold)%"
            item.state = isOn ? .on : .off
        case .header, .separator, .addAccount, .settings, .setUp, .quit:
            break
        }
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            item.preferredImageVisibility = .hidden
        }
        #endif
        return item
    }

    @objc private func chooseBest() {
        handlers.switchToBest()
    }

    @objc private func toggleAutoSwitch() {
        handlers.toggleAutoSwitch()
    }

    @objc private func addAccount() {
        handlers.addAccount()
    }

    @objc private func openSettings() {
        handlers.openSettings()
    }

    @objc private func setUp() {
        handlers.setUp()
    }
}
