# Anelli

The macOS menu bar apps for tracking your Claude Code usage are rough. They all have layered cards of data with outlines and big numbers, and this fat bold text, and I can’t stand them. And the ones that do try to fit in with macOS make these big long menus with charts and lots of rows, and they’re hard to read and do not feel native. And then the settings screens... don’t get me started on the settings screens.

Anelli is just a simple, very native macOS menu bar app that shows how much of your Claude account limits you’ve used. It works off of [claude-swap](https://github.com/realiti4/claude-swap) (`cswap`) by Onur Cetinkol, which is an excellent little tool for managing multiple Claude instances. This is an iteration on/alternative to the menu bar utility that ships with `cswap`.

## Requirements

- macOS 14 or later
- [Claude Code](https://claude.com/claude-code), signed in
- [claude-swap](https://github.com/realiti4/claude-swap) 1.4 or later (Anelli can install it for you)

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
