# Changelog

All notable changes to Anelli. Built from `changelog.d/` at release time; see `changelog.d/README.md`.

## 0.1.0 — December 7, 2026

### Menu

- First release. Anelli is a menu bar front end for claude-swap. It lists every
  saved Claude account with its week, 5-hour and per-model limits, switches
  accounts in one click, and can switch automatically before a limit.

- The menu lists every saved account with its plan and the reset time of its
  closest limit (a countdown such as "Resets in 5h 40m" in its last 24 hours).
  Under it, each limit the account has gets its own line, stacked so they are
  easy to compare: Week, then a model's own weekly limit such as Fable, then the
  5-hour session. Each weekly line says Under pace, On pace or Over pace:
  whether use is below, near or above claude-swap's even spread across the
  week, from one day after the week resets. Meters
  turn orange near the limit. Click a row, or Switch to Best Account, to switch;
  the menu refreshes on open, on a timer and after every switch, and says
  "Couldn't reach claude-swap" when a call fails.

### Menu Bar Icon

- The menu bar icon draws the active account's closest limit as a ring, bar,
  two bars, pie or number. It is a template image that follows the menu bar's
  look, and turns orange near the limit. A dashed ring means claude-swap is not
  set up yet.

### Settings

- Settings has four tabs. General: launch at login, refresh interval,
  notifications, the claude-swap path with its connection status, and updates.
  Menu Bar: five icon styles, the percentage, Used or Remaining, which limit the
  meter follows (the closest, the week, the 5-hour session, or a model's own
  limit such as Fable), the warning level and the account name; every change
  redraws the menu bar icon at once. Auto-Switch: the switch point, where to
  switch to, and which accounts take part, all saved to claude-swap.
  Text fields take the usual editing keys: ⌘A, ⌘C, ⌘V, ⌘X and ⌘Z.

### Accounts

- The Accounts tab lists every saved account. Rename one in place: the name is
  saved when you press Return or click away, a blank name shows the email
  again, and if claude-swap refuses a name its reason shows under the list.
  Take an account out of auto-switch, or remove it after a confirmation. Add
  Account saves the account Claude Code is signed in to, or opens Terminal to
  sign in to another one and picks it up when you come back. Logins that are
  about to expire get a Refresh Login button.

### Auto-Switch

- When Auto-Switch is on, Anelli runs claude-swap's own auto-switch engine
  and restarts it if it stops. The switch point and the choice of account are
  saved to claude-swap. Notifications say when the active account is near its
  limit (once per limit window), when auto-switch changes accounts, and,
  if you turn it on, when a nearly used-up limit resets.
  While auto-switch is off, its other settings are greyed out.

### Setup

- On first run, or from Set Up claude-swap… in the menu, a setup window
  checks three steps: Claude Code is installed and signed in, claude-swap is
  installed, and the first account is saved. It can install claude-swap with
  uv (or pipx) and shows the command it runs. Continue is available once all
  three steps are done.

### Packaging

- Anelli has an app icon made in Icon Composer: a ring of pasta in tomato
  sauce, with an older-style icon for macOS 14 and 15. It ships as a DMG
  signed with Developer ID and notarized by Apple, so it opens with no
  warning, and Sparkle checks for signed updates.
