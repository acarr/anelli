import AnelliCore
import Foundation

@MainActor
protocol SetupEnvironment {
    func claudeCode() async -> ClaudeCodeCheck
    func installer() async -> Installer?
    func install(_ installer: Installer) async -> String?
}

struct SystemSetup: SetupEnvironment {
    var runner: any CommandRunning = ProcessRunner()

    func claudeCode() async -> ClaudeCodeCheck {
        guard let claude = await ToolLocator(tool: "claude").locate() else { return .missing }
        let result = try? await runner.run(claude, arguments: ["auth", "status", "--json"], input: nil, timeout: .seconds(15))
        let status = result.flatMap { try? JSONDecoder().decode(ClaudeAuthStatus.self, from: $0.output) }
        return ClaudeCodeCheck(status: status)
    }

    func installer() async -> Installer? {
        if let uvTool = await ToolLocator(tool: "uv").locate() {
            return .uvTool(uvTool)
        }
        if let pipx = await ToolLocator(tool: "pipx").locate() {
            return .pipx(pipx)
        }
        return nil
    }

    func install(_ installer: Installer) async -> String? {
        do {
            let result = try await runner.run(installer.executable, arguments: installer.arguments, input: nil, timeout: .seconds(300))
            guard result.status != 0 || result.timedOut else { return nil }
            let lastLine = result.errorText.split(separator: "\n").last.map(String.init)
            return result.timedOut ? "The install took too long. Try again." : lastLine ?? "The install didn’t finish. Try again."
        } catch {
            return error.localizedDescription
        }
    }
}

struct DemoSetup: SetupEnvironment {
    func claudeCode() async -> ClaudeCodeCheck {
        .signedIn(email: "new@example.com")
    }

    func installer() async -> Installer? {
        .uvTool(URL(fileURLWithPath: "/usr/bin/true"))
    }

    func install(_ installer: Installer) async -> String? {
        try? await Task.sleep(for: .seconds(2))
        return nil
    }
}
