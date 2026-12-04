@testable import Anelli
import AnelliCore
import AppKit
import Testing

@MainActor
final class HandlerLog {
    var events: [String] = []

    var handlers: MenuHandlers {
        MenuHandlers(
            switchTo: { [weak self] number in self?.events.append("switch \(number)") },
            switchToBest: { [weak self] in self?.events.append("best") },
            toggleAutoSwitch: { [weak self] in self?.events.append("auto") },
            addAccount: { [weak self] in self?.events.append("add") },
            openSettings: { [weak self] in self?.events.append("settings") },
            setUp: { [weak self] in self?.events.append("setup") }
        )
    }
}

@MainActor
struct MenuBuilderTests {
    let now = Date(timeIntervalSince1970: 1_796_403_600)

    func entries(autoSwitch: Bool = true, threshold: Int = 90) -> [MenuEntry] {
        let accounts = [
            Account(number: 1, name: "Work", email: "work@example.com", plan: "Ultra",
                    limits: [UsageLimit(kind: .week, usedPercent: 61, resetsAt: nil)], isActive: true),
            Account(number: 2, name: "Personal", email: "personal@example.com", plan: "Pro",
                    limits: [UsageLimit(kind: .week, usedPercent: 23, resetsAt: nil)], isActive: false),
        ]
        let state = MenuState(phase: .ready, accounts: accounts, updatedAt: now, autoSwitch: autoSwitch, threshold: threshold)
        return MenuPlan.entries(for: state, style: RowStyle(), now: now)
    }

    @Test func buildsTheMenuInOrder() {
        let menu = NSMenu()
        let log = HandlerLog()
        MenuBuilder(handlers: log.handlers).apply(entries(), to: menu)
        let titles = menu.items.map { $0.isSeparatorItem ? "-" : ($0.view == nil ? $0.title : "row") }
        #expect(titles == [
            "Claude Accounts", "row", "row", "At 90%, switches to Personal", "-",
            "Switch to Best Account", "Auto-Switch at 90%", "-", "Add Account…", "Settings…", "-", "Quit Anelli",
        ])
        #expect(menu.items[6].state == .on)
        #expect(menu.items[3].isEnabled == false)
        #expect(menu.items[9].keyEquivalent == ",")
        #expect(menu.items[11].keyEquivalent == "q")
    }

    @Test func updatesInPlaceWhenOnlyTheValuesChange() {
        let menu = NSMenu()
        let log = HandlerLog()
        let builder = MenuBuilder(handlers: log.handlers)
        builder.apply(entries(), to: menu)
        let rowItem = menu.items[1]
        builder.apply(entries(autoSwitch: false, threshold: 80), to: menu)
        #expect(menu.items[1] === rowItem)
        #expect(menu.items[6].title == "Auto-Switch at 80%")
        #expect(menu.items[6].state == .off)
        #expect(menu.items[3].title.hasPrefix("Updated"))
        #expect(log.events.isEmpty)
    }

    @Test func itemsCallTheirHandlers() throws {
        let menu = NSMenu()
        let log = HandlerLog()
        let builder = MenuBuilder(handlers: log.handlers)
        builder.apply(entries(), to: menu)
        for index in [5, 6, 8, 9] {
            menu.performActionForItem(at: index)
        }
        let row = try #require(menu.items[2].view as? AccountRowView)
        #expect(row.accessibilityPerformPress())
        #expect(log.events == ["best", "auto", "add", "settings", "switch 2"])
        withExtendedLifetime(builder) {}
    }

    @Test func setupMenuOffersOnlySetUpAndQuit() {
        let menu = NSMenu()
        let log = HandlerLog()
        let state = MenuState(phase: .notInstalled, accounts: [])
        let builder = MenuBuilder(handlers: log.handlers)
        builder.apply(MenuPlan.entries(for: state, style: RowStyle(), now: now), to: menu)
        #expect(menu.items.map(\.title) == ["Set Up claude-swap…", "", "Quit Anelli"])
        menu.performActionForItem(at: 0)
        #expect(log.events == ["setup"])
        withExtendedLifetime(builder) {}
    }
}

@MainActor
struct AccountRowViewTests {
    @Test func readsAsARadioButton() {
        let account = Account(number: 1, name: "Work", email: "work@example.com", plan: "Ultra",
                              limits: [UsageLimit(kind: .week, usedPercent: 61, resetsAt: nil)], isActive: true)
        let row = AccountRowView(content: AccountRowContent(account: account, style: RowStyle(), now: Date())) { _ in
            Issue.record("Reading the row must not switch")
        }
        #expect(row.isAccessibilityElement())
        #expect(row.accessibilityRole() == .radioButton)
        #expect(row.accessibilityLabel() == "Work, Ultra plan, weekly 61 percent used, ready")
        #expect((row.accessibilityValue() as? NSNumber)?.boolValue == true)
        #expect(row.frame.size == NSSize(width: 350, height: 46))
    }

    @Test func eachLimitAddsALine() throws {
        let account = Account(number: 1, name: "Work", email: "work@example.com", plan: "Ultra",
                              limits: [UsageLimit(kind: .week, usedPercent: 61, resetsAt: nil),
                                       UsageLimit(kind: .model("Fable"), usedPercent: 34, resetsAt: nil),
                                       UsageLimit(kind: .session, usedPercent: 12, resetsAt: nil)],
                              isActive: true)
        let content = AccountRowContent(account: account, style: RowStyle(), now: Date())
        let row = AccountRowView(content: content) { _ in
            Issue.record("Measuring the row must not switch")
        }
        #expect(row.frame.height == 80)
        #expect(AccountRowView.labelWidth(for: [content]) > AccountRowView.Metrics.labelWidth)
    }

    @Test func everyRowSharesTheWidestLabel() throws {
        let fable = UsageLimit(kind: .model("Fable"), usedPercent: 34, resetsAt: nil)
        let week = UsageLimit(kind: .week, usedPercent: 23, resetsAt: nil)
        let accounts = [
            Account(number: 1, name: "Work", email: "work@example.com", limits: [week, fable], isActive: true),
            Account(number: 2, name: "Personal", email: "personal@example.com", limits: [week], isActive: false),
        ]
        let state = MenuState(phase: .ready, accounts: accounts, updatedAt: Date())
        let menu = NSMenu()
        let log = HandlerLog()
        MenuBuilder(handlers: log.handlers).apply(MenuPlan.entries(for: state, style: RowStyle(), now: Date()), to: menu)
        let rows = menu.items.compactMap { $0.view as? AccountRowView }
        #expect(rows.count == 2)
        #expect(rows.map(\.labelWidth) == [rows[0].labelWidth, rows[0].labelWidth])
        #expect(rows[0].labelWidth > AccountRowView.Metrics.labelWidth)
        #expect(rows.map(\.frame.height) == [63, 46])
    }

    @Test func highlightFollowsTheMenu() {
        let account = Account(number: 1, name: "Work", email: "work@example.com", limits: [], isActive: false)
        let row = AccountRowView(content: AccountRowContent(account: account, style: RowStyle(), now: Date())) { _ in
            Issue.record("Highlighting must not switch")
        }
        #expect(!row.isHighlighted)
        row.show(highlighted: true)
        #expect(row.isHighlighted)
        row.show(highlighted: false)
        #expect(!row.isHighlighted)
    }
}

@MainActor
struct AppSettingsTests {
    @Test func changesAreSavedAndReadBack() throws {
        let suite = "dev.oddly.anelli.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        #expect(settings.iconStyle == .ring)
        #expect(settings.warnAt == 85)
        #expect(settings.autoSwitch)
        settings.iconStyle = .pie
        settings.warnAt = 95
        settings.showName = true
        settings.refreshInterval = .manual
        let reread = AppSettings(defaults: defaults)
        #expect(reread.iconStyle == .pie)
        #expect(reread.meterOptions.warnAt == 95)
        #expect(reread.meterOptions.showName)
        #expect(reread.refreshInterval == .manual)
    }

    @Test func unknownStoredValuesFallBackToTheDefaults() throws {
        let suite = "dev.oddly.anelli.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("hexagon", forKey: AppSettings.Key.iconStyle)
        defaults.set(42, forKey: AppSettings.Key.warnAt)
        let settings = AppSettings(defaults: defaults)
        #expect(settings.iconStyle == .ring)
        #expect(settings.warnAt == 85)
    }
}
