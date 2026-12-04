@testable import Anelli
import AnelliCore
import AppKit
import Foundation
import Testing

@MainActor
struct SettingsTests {
    func defaults() throws -> UserDefaults {
        let name = "SettingsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func store(_ scenario: DemoCSwap.Scenario = .standard) -> AccountStore {
        AccountStore(source: CSwapSource(mode: .fixed(DemoCSwap(scenario: scenario))))
    }

    @Test func showOpensTheAskedForTab() throws {
        let defaults = try defaults()
        let store = store()
        let controller = SettingsWindowController(context: SettingsContext(
            settings: AppSettings(defaults: defaults),
            store: store,
            loginItem: LoginItem(defaults: defaults),
            updater: Updater(bundle: Bundle(for: AppDelegate.self)),
            addAccount: AddAccountFlow(store: store) { _ in },
            actions: SettingsActions(chooseCSwap: {}, refreshLogin: { _ in })
        ))
        for tab in [SettingsTab.autoSwitch, .menuBar, .accounts] {
            controller.show(tab)
            #expect(controller.selectedTab == tab)
            #expect(controller.window?.title == tab.title)
        }
        controller.close()
    }

    @Test func menuBarIconRedrawsWhenASettingChanges() async throws {
        let settings = AppSettings(defaults: try defaults())
        let store = store()
        await store.refresh()
        let handlers = MenuHandlers(switchTo: { _ in }, switchToBest: {}, toggleAutoSwitch: {}, addAccount: {}, openSettings: {}, setUp: {})
        let controller = StatusItemController(store: store, settings: settings, handlers: handlers)
        #expect(controller.menuItems.count > 5)
        let ring = try #require(controller.buttonImage)
        settings.iconStyle = .bar
        let bar = try await redrawn(from: ring) { controller.buttonImage }
        #expect(bar.size.width > ring.size.width)
    }

    private func redrawn(from old: NSImage, _ current: () -> NSImage?) async throws -> NSImage {
        for _ in 0 ..< 50 {
            if let image = current(), image !== old {
                return image
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try #require(current().flatMap { $0 === old ? nil : $0 })
    }
}

@MainActor
struct AddAccountFlowTests {
    @Test func anUnsavedLoginIsAddedWithItsName() async {
        let store = AccountStore(source: CSwapSource(mode: .fixed(DemoCSwap(scenario: .empty))))
        let flow = AddAccountFlow(store: store) { _ in }
        await flow.begin()
        #expect(flow.isPresented)
        #expect(flow.step == .ready(.unsaved(email: "new@example.com", plan: "Pro")))
        #expect(flow.offersAdd)
        #expect(flow.canAdd)
        flow.name = "  First  "
        flow.includeInRotation = false
        await flow.add()
        #expect(!flow.isPresented)
        #expect(store.accounts.map(\.name) == ["First"])
        #expect(store.accounts.first?.inRotation == false)
    }

    @Test func aSavedLoginCanOnlySignInWithAnotherAccount() async {
        let store = AccountStore(source: CSwapSource(mode: .fixed(DemoCSwap(scenario: .standard))))
        await store.refresh()
        var opened: [[String]] = []
        let flow = AddAccountFlow(store: store) { opened.append($0) }
        await flow.begin()
        #expect(flow.step == .ready(.saved(name: "Work")))
        #expect(!flow.offersAdd)
        #expect(!flow.canAdd)
        flow.name = "Spare"
        flow.signInWithAnotherAccount()
        #expect(opened == [["login", "--alias", "Spare"]])
        #expect(flow.step == .waitingForSignIn)
        await flow.appBecameActive()
        #expect(flow.isPresented)
    }
}
