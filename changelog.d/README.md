# Changelog fragments

This folder is the **pending pool** of changelog entries. Every PR that changes
the app drops one small Markdown file here that says what it did, while the
context is fresh. A release compiles them into `CHANGELOG.md` and deletes them:

```bash
ruby scripts/changelog.rb compile 0.2.0 --summary "One line about the release" --draft  # preview
ruby scripts/changelog.rb compile 0.2.0 --summary "One line about the release"
```

**Unreleased = the files in this folder.**

CI (`.github/workflows/gate-changelog.yml`) fails a PR that changes `Anelli/`,
`Packages/AnelliCore/Sources/` or `project.yml` without adding a fragment.
Label the PR `skip-changelog` when it truly needs none (a revert, a test-only
change).

Validate with:

```bash
ruby scripts/changelog.rb check                         # every pending fragment
ruby scripts/changelog.rb check changelog.d/+my-change.md
```

## File name

Start with `+`, like `+faster-refresh.md`. The name only has to be unique and
descriptive. The metadata lives in the frontmatter.

## Format

```markdown
---
issues: [12]
pr: 14
category: feature
section: Menu
releasenote: "Click an account in the menu to switch to it"
---
Each account row in the menu now switches to that account when clicked. The
menu closes and the usage refreshes right away.
```

| Field | Required | Notes |
|-------|----------|-------|
| `issues` | no | GitHub issue numbers, like `[12, 13]`. Each becomes a link. |
| `pr` | no | PR number. Add it once the PR exists. |
| `category` | **yes** | `feature`, `improvement`, `fix` or `infra`. Every `fix` lands under **Bug Fixes**, whatever its section. |
| `section` | **yes** | The heading it groups under (list below). |
| `releasenote` | no | One line for users, 20 words or fewer. **Omit** it for changes users can't notice. |
| body | **yes** | The detailed `CHANGELOG.md` entry. |

### Sections

`Menu` · `Menu Bar Icon` · `Settings` · `Accounts` · `Auto-Switch` · `Setup` ·
`Updates` · `Packaging` · `Dev Infrastructure`

A new section name works too; it sorts after these. The list lives in
`SECTIONS` in `scripts/changelog.rb`.

## Writing style

- **`releasenote`**: like the "What's New" text in an update window. Lead with
  what the user can now do or see. No jargon, no marketing words.
- **Body**: past tense. User impact first, then the cause and scope. Don't
  write links; they are built from `issues` and `pr`.
