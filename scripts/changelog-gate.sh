#!/usr/bin/env bash
# changelog-gate.sh — the check behind `Gate: Changelog`
# (.github/workflows/gate-changelog.yml). Fails when the PR changes shipped
# code but adds no changelog.d/ fragment; validates the fragments it adds.
#
# Env: BASE_SHA, HEAD_SHA (the PR's base and head), LABELS (comma-separated).
# Run it by hand against a branch:
#   BASE_SHA=$(git merge-base origin/main HEAD) HEAD_SHA=HEAD LABELS= scripts/changelog-gate.sh
set -euo pipefail

: "${BASE_SHA:?}" "${HEAD_SHA:?}"
LABELS=${LABELS:-}

if echo ",${LABELS}," | grep -q ",skip-changelog,"; then
  echo "✅ skip-changelog label present — fragment not required."
  exit 0
fi

# Three-dot diff: only what this PR introduced since the merge base.
changed=$(git diff --name-only "$BASE_SHA...$HEAD_SHA")

# Fragments this PR added, copied, edited or renamed. Deletions come from a release.
fragments=$(git diff --name-only --diff-filter=ACMR "$BASE_SHA...$HEAD_SHA" -- 'changelog.d/*.md' \
              | grep -vE '^changelog\.d/README\.md$' || true)

if [ -n "$fragments" ]; then
  echo "Validating fragments:"
  echo "$fragments"
  # A read loop, not `mapfile`: macOS's bash 3.2 has no mapfile.
  fragment_files=()
  while IFS= read -r file; do fragment_files+=("$file"); done <<< "$fragments"
  ruby scripts/changelog.rb check "${fragment_files[@]}"
  exit 0
fi

if ! echo "$changed" | grep -qE '^(Anelli/|Packages/AnelliCore/Sources/|project\.yml$)'; then
  echo "✅ No shipped code changed — fragment not required."
  exit 0
fi

echo "::error::This PR changes shipped code but adds no changelog fragment."
echo ""
echo "Add one with the /changelog skill (or by hand) under changelog.d/."
echo "See changelog.d/README.md for the format."
echo "If this PR genuinely needs no entry, add the 'skip-changelog' label."
exit 1
