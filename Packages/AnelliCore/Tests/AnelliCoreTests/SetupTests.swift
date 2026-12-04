import AnelliCore
import Foundation
import Testing

struct SetupChecklistTests {
    let uvTool = Installer.uvTool(URL(fileURLWithPath: "/opt/homebrew/bin/uv"))

    @Test func theFirstUnfinishedStepIsCurrent() {
        let list = SetupChecklist(claudeCode: .signedIn(email: "work@example.com"), cswap: .installing(uvTool), hasAccount: false)
        #expect(list.mark(.claudeCode) == .done)
        #expect(list.mark(.cswap) == .current)
        #expect(list.mark(.account) == .waiting)
        #expect(!list.canContinue)
        #expect(list.claudeCodeDetail == "Installed and signed in as work@example.com")
    }

    @Test func aLaterStepCanBeDoneFirst() {
        let list = SetupChecklist(claudeCode: .signedOut, cswap: .installed, hasAccount: false)
        #expect(list.mark(.claudeCode) == .current)
        #expect(list.mark(.cswap) == .done)
        #expect(list.mark(.account) == .waiting)
    }

    @Test func continueNeedsEveryStep() {
        let list = SetupChecklist(claudeCode: .signedIn(email: "work@example.com"), cswap: .installed, hasAccount: true)
        #expect(SetupChecklist.Step.allCases.map(list.mark) == [.done, .done, .done])
        #expect(list.canContinue)
    }

    @Test func installersRunTheirOwnCommand() {
        #expect(uvTool.arguments == ["tool", "install", "claude-swap"])
        #expect(uvTool.command == Installer.suggestedCommand)
        #expect(Installer.pipx(URL(fileURLWithPath: "/usr/local/bin/pipx")).command == "pipx install claude-swap")
    }

    @Test func claudeAuthStatusBecomesACheck() throws {
        let status = try JSONDecoder().decode(ClaudeAuthStatus.self, from: Data(#"{"loggedIn":true,"email":"work@example.com"}"#.utf8))
        #expect(ClaudeCodeCheck(status: status) == .signedIn(email: "work@example.com"))
        let out = try JSONDecoder().decode(ClaudeAuthStatus.self, from: Data(#"{"loggedIn":false}"#.utf8))
        #expect(ClaudeCodeCheck(status: out) == .signedOut)
        #expect(ClaudeCodeCheck(status: nil) == .signedOut)
    }
}
