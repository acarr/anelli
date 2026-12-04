# Anelli

A native macOS menu bar app for people with more than one Claude account. It shows each account's usage, switches accounts in one click, and can switch automatically before a limit. It is a front end for [claude-swap](https://github.com/realiti4/claude-swap) (`cswap`): claude-swap does every account operation; Anelli shows what it reports and runs its commands.

## Product rules

- **claude-swap owns the accounts.** Never read or write the Keychain or Claude Code's credential files. Listing, switching, adding, removing, rotation, aliases, auto-switching and settings all go through `cswap` (`Packages/AnelliCore/Sources/AnelliCore/CSwap/CSwapClient.swift`). If cswap can't do something, propose the change upstream; don't work around it.
- **Auto-switching is cswap's engine.** Anelli supervises `cswap auto --json` and writes `autoswitch.*` with `cswap config set`. It has no switch logic of its own.
- **Look like Apple made it.** A real `NSMenu`, a monochrome template icon, the system font, system colors. Color only near a limit (`systemOrange`); nothing is red.
- **An account has one, two or three limits** (week, 5-hour session, per-model weekly like Fable). Never draw a meter for a limit an account doesn't have. The closest limit (highest percent used) drives the icon, the reset text, auto-switch and Switch to Best Account.
- **Settings change things live.** The Menu Bar tab redraws the real menu bar icon at once.
- **Public repo.** No real emails, account IDs, org names or tokens in fixtures, tests, screenshots or logs. Fixtures from real output are scrubbed.

## Testing

- **Real cswap is read-only in tests and checks**: `list`, `status`, `config` (reading), `--help`. Anything that changes accounts or settings runs against `DemoCSwap` (`make demo`, the tests) or the fixtures. A real switch only happens when Alex asks.
- Debug builds (Anelli Dev) run `cswap auto --json --dry-run`: they report, but never switch. Only Release switches for real.
- Swift Testing throughout. Rules belong in AnelliCore with tests; the app target holds AppKit/SwiftUI and its own tests in `AnelliTests/`. A test that cannot fail is not a test.
- Debug launch arguments: `-AnelliDemo <standard|nearLimit|signInAgain|empty>`, `-AnelliAppearance <light|dark>`, `-AnelliOpenMenu YES`, `-AnelliOpenSettings <general|menuBar|accounts|autoSwitch|addAccount>`, `-AnelliOpenSetup YES`, `-AnelliSnapshot <file.png>` (draws the open window into the file and quits; `make screenshots` uses it, so windows need no Screen Recording permission).

## Commands

```bash
make check         # everything CI gates: format-check, lint, changelog, tests, deadcode
make run           # Anelli Dev on your real claude-swap
make demo          # Anelli Dev on made-up accounts (SCENARIO=nearLimit etc.)
make screenshots   # menu and Settings, light and dark, into build/screenshots/
make release       # Developer ID build, notarized DMG, Sparkle zip and appcast in build/release/
make repo-audit    # GitHub's protections for acarr/anelli are all on
```

`make help` lists the rest. `Anelli.xcodeproj` is generated. Edit `project.yml`, not the project.

## CI and changelog

- Every PR runs `CI: Lint`, `CI: macOS` and `Gate: Changelog` on GitHub-hosted runners. Run `make check` before a PR.
- A new Swift warning fails CI. So does unused code (Periphery): delete it, or mark a false positive `// periphery:ignore - <reason>`.
- SwiftLint errors are crash risks (`!`, `as!`, `try!`), correctness traps and legibility (return early, whole words, a label on every Bool, no 3-value tuples, lines of 140 at most). Fix the code; disable a line only for a real invariant, with the reason in the directive: `// swiftlint:disable:next <rule> - <reason>`.
- No comments in Swift (`no_comments` in `.swiftlint.yml`, and `.swiftlint-comments.yml` for tests and scripts): say it in a name, a type or a test. `// MARK:` and tool directives stay. No `@unchecked Sendable`, `nonisolated(unsafe)` or `assumeIsolated` without a disable and its reason. Ruby scripts have no comments either (`scripts/tests/comment_rules_test.rb`): how to run a script is in its `--help`. Config files, workflows and shell scripts keep their comments.
- Every PR that changes `Anelli/`, `Packages/AnelliCore/Sources/` or `project.yml` adds a fragment in `changelog.d/` (format in `changelog.d/README.md`). The `skip-changelog` label opts out. Never edit `CHANGELOG.md` by hand: `ruby scripts/changelog.rb compile <version>` builds it at release time.
- Workflows use `pull_request`, never `pull_request_target` or `workflow_run`; every action is pinned to a commit SHA; every downloaded tool is checked against its sha256. Signing secrets live only in the `release` environment.

## Conventions

- Swift 6 language mode, strict concurrency. Deployment target macOS 14. Zero warnings.
- No private API.
- A correction that can come up again becomes a check (a lint rule with a message that says what to do, a type, a test), not a line in this file.
- Commit locally at phase boundaries. Do not push or open PRs unless asked.
