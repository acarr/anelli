import AnelliCore
import Foundation

@MainActor
final class CSwapSource {
    enum Mode {
        case installed(customPath: @MainActor () -> String)
        case fixed(any CommandRunning)
    }

    static let demoExecutable = URL(fileURLWithPath: "/usr/bin/true")

    private let mode: Mode
    private var located: URL?
    private var locatedFor: String?

    init(mode: Mode) {
        self.mode = mode
    }

    var path: String? {
        switch mode {
        case .installed: located?.path
        case .fixed: "Demo claude-swap"
        }
    }

    func client() async -> CSwapClient? {
        switch mode {
        case let .fixed(runner):
            return CSwapClient(executable: Self.demoExecutable, runner: runner)
        case let .installed(customPath):
            let custom = customPath()
            if let located, locatedFor == custom, FileManager.default.isExecutableFile(atPath: located.path) {
                return CSwapClient(executable: located)
            }
            let found = await ToolLocator(tool: "cswap").locate(customPath: custom)
            located = found
            locatedFor = custom
            return found.map { CSwapClient(executable: $0) }
        }
    }

    func forget() {
        located = nil
        locatedFor = nil
    }
}
