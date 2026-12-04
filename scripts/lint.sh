#!/bin/bash
# SwiftLint, as CI: Lint runs it: `.swiftlint.yml` over the app and the core
# package, then the no-comments rule over everything else. Extra arguments go
# to both runs (CI passes `--reporter github-actions-logging`).
set -euo pipefail

swiftlint="${SWIFTLINT:-swiftlint}"
status=0
"$swiftlint" lint --strict --quiet "$@" || status=$?
"$swiftlint" lint --strict --quiet --config .swiftlint-comments.yml "$@" || status=$?
exit "$status"
