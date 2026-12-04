# Anelli

A small macOS menu bar app that shows how much of each Claude account's usage
limits you've used, and switches accounts in one click.

Anelli is a front end for [claude-swap](https://github.com/realiti4/claude-swap)
(`cswap`) by Onur Cetinkol. claude-swap does the real work: it saves your
Claude Code logins, reads usage, and switches accounts. Anelli shows what it
reports and tells it what to do. Anelli never reads your credentials itself.

## Requirements

- macOS 14 or later
- [Claude Code](https://claude.com/claude-code), signed in
- [claude-swap](https://github.com/realiti4/claude-swap) 1.4 or later
  (Anelli can install it for you)

## Install

Download the DMG from [Releases](https://github.com/acarr/anelli/releases).

## Build from source

```bash
brew install xcodegen swiftlint swiftformat periphery
make run       # build and open Anelli Dev
make check     # everything CI checks
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Anelli is not made by, affiliated with or endorsed by Anthropic. Claude and
Claude Code are trademarks of Anthropic.
