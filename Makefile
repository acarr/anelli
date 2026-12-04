SHELL := /bin/bash

.PHONY: help project build run demo test test-core test-app format format-check lint deadcode changelog-check check \
	screenshots dmg-background dmg release release-preflight repo-audit

# Builds, tests and checks go into build/ (gitignored), apart from any Anelli that runs from
# elsewhere: killing a leftover test host never touches it.
DERIVED_DATA := $(CURDIR)/build
APP := $(DERIVED_DATA)/Build/Products/Debug/Anelli.app
XCODEBUILD := xcodebuild -project Anelli.xcodeproj -scheme Anelli -configuration Debug \
	-destination 'platform=macOS,arch=arm64' -derivedDataPath $(DERIVED_DATA)

help:
	@echo "Usage: make <target>"
	@echo ""
	@echo "  project          Generate Anelli.xcodeproj from project.yml (XcodeGen)"
	@echo "  build            Build Debug (Anelli Dev)"
	@echo "  run              Build Debug and open it, using your real claude-swap"
	@echo "  demo             Build Debug and open it on made-up accounts (SCENARIO=standard|nearLimit|signInAgain|empty)"
	@echo "  test             AnelliCore tests, then the app's tests (warnings are errors, as CI)"
	@echo "  test-core        AnelliCore tests only (swift test, no app)"
	@echo "  test-app         The app's tests only (AnelliTests, app-hosted)"
	@echo "  format           Format all Swift files (SwiftFormat, .swiftformat)"
	@echo "  format-check     Check formatting without changing files (as CI: Lint does)"
	@echo "  lint             SwiftLint (.swiftlint.yml + .swiftlint-comments.yml), as CI: Lint does"
	@echo "  deadcode         Unused code with Periphery (.periphery.yml), as CI: macOS does"
	@echo "  changelog-check  Validate the pending changelog.d/ fragments, and test the scripts"
	@echo "  check            Everything CI gates, in CI order"
	@echo ""
	@echo "  screenshots      The menu and every Settings tab, light and dark, into build/screenshots/"
	@echo "  dmg-background   Draw the DMG window's background from scripts/release/dmg/layout.json"
	@echo "  dmg              An ad hoc signed DMG with the release look, to check it (not for sharing)"
	@echo "  release-preflight  Check the Developer ID certificate, the notary login, dmgbuild and Sparkle's key"
	@echo "  release          Developer ID build, notarized, in a DMG + Sparkle zip + appcast (build/release/)"
	@echo "  repo-audit       Check GitHub's settings for acarr/anelli: rulesets, Actions, the release environment"

project:
	xcodegen generate --quiet

build: project
	$(XCODEBUILD) build -quiet

run: build
	open $(APP)

SCENARIO ?= standard
demo: build
	open -n $(APP) --args -AnelliDemo $(SCENARIO)

test: test-core test-app

test-core:
	swift test --package-path Packages/AnelliCore -Xswiftc -warnings-as-errors

test-app: project
	@mkdir -p build
	@pkill -9 -f "$(DERIVED_DATA)/Build/Products/" || true
	set -o pipefail; $(XCODEBUILD) test WARNINGS_AS_ERRORS=YES COMPILER_INDEX_STORE_ENABLE=YES \
		-quiet 2>&1 | tee build/build-app.log
	@! grep -E '\.swift:[0-9]+:[0-9]+: warning:' build/build-app.log | grep -v '/SourcePackages/' | sort -u | grep . \
		|| (echo "The build printed Swift warnings (CI fails on them)." && false)

format:
	swiftformat . --quiet

format-check:
	swiftformat . --lint --quiet

lint:
	scripts/lint.sh

# Reads the index the app build wrote (test-app builds with the index store on).
deadcode: project
	@test -d $(DERIVED_DATA)/Index.noindex/DataStore || $(MAKE) test-app
	periphery scan --skip-build --strict --index-store-path $(DERIVED_DATA)/Index.noindex/DataStore

changelog-check:
	ruby scripts/changelog.rb check
	@for test in scripts/tests/*_test.rb; do ruby "$$test" || exit 1; done

check: format-check lint changelog-check test-core test-app deadcode

screenshots: build
	scripts/screenshots.sh $(APP) build/screenshots

dmg-background:
	swift scripts/release/dmg/background.swift

dmg: project
	ruby scripts/release.rb dmg-preview

release-preflight:
	ruby scripts/release.rb preflight

release:
	ruby scripts/release.rb build

repo-audit:
	ruby scripts/repo-audit.rb acarr/anelli
