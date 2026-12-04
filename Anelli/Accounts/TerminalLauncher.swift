import AppKit

enum TerminalLauncher {
    static func script(running executable: URL, arguments: [String], removing path: String) -> String {
        let command = ([executable.path] + arguments).map(shellQuoted).joined(separator: " ")
        return """
            #!/bin/zsh
            export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
            rm -f \(shellQuoted(path))
            clear
            \(command)
            echo
            echo "Done. You can close this window and go back to Anelli."

            """
    }

    static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    @MainActor
    static func run(_ executable: URL, arguments: [String]) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Anelli", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "sign-in-\(UUID().uuidString).command")
        let text = script(running: executable, arguments: arguments, removing: file.path)
        try text.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        NSWorkspace.shared.open(file)
    }
}
