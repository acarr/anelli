import Foundation

public struct ToolLocator: Sendable {
    public var tool: String
    public var home: String
    public var isExecutable: @Sendable (String) -> Bool
    public var shellLookup: @Sendable (String) async -> String?

    public init(
        tool: String,
        home: String = NSHomeDirectory(),
        isExecutable: @escaping @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) },
        shellLookup: @escaping @Sendable (String) async -> String? = ToolLocator.loginShellLookup
    ) {
        self.tool = tool
        self.home = home
        self.isExecutable = isExecutable
        self.shellLookup = shellLookup
    }

    public func candidates(customPath: String?) -> [String] {
        var paths: [String] = []
        if let customPath, !customPath.isEmpty {
            paths.append((customPath as NSString).expandingTildeInPath)
        }
        paths += ["\(home)/.local/bin/\(tool)", "/opt/homebrew/bin/\(tool)", "/usr/local/bin/\(tool)"]
        return paths
    }

    public func locate(customPath: String? = nil) async -> URL? {
        if let found = candidates(customPath: customPath).first(where: isExecutable) {
            return URL(fileURLWithPath: found)
        }
        guard let found = await shellLookup(tool), found.hasPrefix("/"), isExecutable(found) else { return nil }
        return URL(fileURLWithPath: found)
    }

    public static let loginShellLookup: @Sendable (String) async -> String? = { tool in
        guard tool.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        let result = try? await ProcessRunner().run(
            URL(fileURLWithPath: "/bin/zsh"),
            arguments: ["-lc", "command -v \(tool)"],
            input: nil,
            timeout: .seconds(5)
        )
        guard let result, result.status == 0, !result.timedOut else { return nil }
        let path = String(decoding: result.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.split(separator: "\n").last.map(String.init)
    }
}
