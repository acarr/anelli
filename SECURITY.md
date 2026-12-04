# Security

## Reporting a problem

Please report security problems privately, through
[Report a vulnerability](https://github.com/acarr/anelli/security/advisories/new)
on this repository's Security tab. Don't open a public issue.

You'll get an answer within a week.

## What Anelli touches

- Anelli never reads or writes the Keychain or Claude Code's credential files.
  It runs the `cswap` command-line tool, which does.
- Anelli runs `cswap`, `claude auth status`, and, when you ask it to install
  claude-swap, `uv tool install claude-swap` or `pipx install claude-swap`.
- Updates come through Sparkle. Every update is signed with Anelli's EdDSA key
  and with the same Developer ID as the app; Sparkle refuses anything else.

## How releases are protected

- Only the maintainer can merge to `main` or create a `v*` tag.
- Release builds run only from a `v*` tag on `main`, in a GitHub environment
  that needs the maintainer's approval. Pull requests never see signing keys.
