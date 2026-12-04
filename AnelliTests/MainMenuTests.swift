import AppKit
@testable import Anelli
import Testing

@MainActor
struct MainMenuTests {
    @Test func textFieldsGetTheStandardEditingKeys() {
        let items = MainMenu.make().items.flatMap { $0.submenu?.items ?? [] }
        let keys = Dictionary(
            items.compactMap { item in item.action.map { (NSStringFromSelector($0), item.keyEquivalent) } },
            uniquingKeysWith: { first, _ in first }
        )
        #expect(keys["selectAll:"] == "a")
        #expect(keys["copy:"] == "c")
        #expect(keys["paste:"] == "v")
        #expect(keys["cut:"] == "x")
        #expect(keys["undo:"] == "z")
        #expect(keys["redo:"] == "z")
        #expect(keys["performClose:"] == "w")
        #expect(keys["terminate:"] == "q")
    }

    @Test func theAppInstallsIt() {
        #expect(NSApp.mainMenu?.items.compactMap(\.submenu?.title) == ["Anelli", "Edit"])
    }
}
