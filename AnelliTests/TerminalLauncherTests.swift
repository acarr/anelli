@testable import Anelli
import Foundation
import Testing

struct TerminalLauncherTests {
    @Test func everyArgumentIsQuotedForTheShell() {
        let script = TerminalLauncher.script(
            running: URL(fileURLWithPath: "/Users/me/.local/bin/cswap"),
            arguments: ["login", "--alias", "Bob's $(rm -rf ~) `x`"],
            removing: "/tmp/a b.command"
        )
        #expect(script.contains(#"'/Users/me/.local/bin/cswap' 'login' '--alias' 'Bob'\''s $(rm -rf ~) `x`'"#))
        #expect(script.contains("rm -f '/tmp/a b.command'"))
        #expect(script.hasPrefix("#!/bin/zsh\n"))
    }

    @Test func quotingSurvivesARealShell() throws {
        let tricky = "it's \"$HOME\" `date` ;|&"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", "printf %s " + TerminalLauncher.shellQuoted(tricky)]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        #expect(output == tricky)
    }
}
