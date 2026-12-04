# Contributing

Thanks for helping. Bug reports and small, focused pull requests are welcome.

## Before you start

- Anelli is a front end for [claude-swap](https://github.com/realiti4/claude-swap).
  Account logic (switching, logins, usage, auto-switch rules) belongs in
  claude-swap. Anelli should only show what it reports and run its commands.
- Anelli never reads the Keychain or Claude Code's files. A change that does
  won't be merged.

## Building

```bash
brew install xcodegen swiftlint swiftformat periphery
make run        # Anelli Dev, on your real claude-swap
make demo       # Anelli Dev on made-up accounts; changes nothing real
make check      # everything CI checks: format, lint, tests, unused code
```

`Anelli.xcodeproj` is generated from `project.yml`. Edit `project.yml`, then
`make project`.

## Pull requests

- Run `make check` first.
- Add a changelog fragment in `changelog.d/` (see its README).
- Tests use the demo claude-swap (`DemoCSwap`) or fixtures in
  `Packages/AnelliCore/Tests/AnelliCoreTests/Fixtures/`. Never put real
  emails, tokens or account IDs in a fixture or a screenshot.
- Workflows from first-time contributors run after a maintainer approves them.
