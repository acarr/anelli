import AppKit
import SwiftUI

@MainActor
final class SetupWindowController: NSWindowController {
    let model: SetupModel

    init(model: SetupModel, finish: @escaping () -> Void) {
        self.model = model
        let host = NSHostingController(rootView: SetupView(model: model, addAccount: model.addAccount, finish: finish))
        host.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "Set Up Anelli"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("setup")
        super.init(window: window)
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        Task { await model.check() }
    }
}
