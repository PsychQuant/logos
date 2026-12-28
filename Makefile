.PHONY: help build bundle run install uninstall clean release-signed package-check sign-check tests smoke coverage hosted-tests

APP_NAME        := Logos
BUILD_DIR       := .build
APP_BUNDLE      := $(BUILD_DIR)/$(APP_NAME).app
INSTALL_PATH    := /Applications/$(APP_NAME).app

# Developer ID notarization config (from ~/.claude/CLAUDE.md).
# Override at command line: make release-signed DEVELOPER_ID=...
DEVELOPER_ID    ?= F2523DCF6D02BE99B67C7D27F633119292DA4934
NOTARY_PROFILE  ?= che-mcps-notary

# #101: stable signing identity for DEV bundles. Ad-hoc (`--sign -`) anchors the
# designated requirement to the CDHash, which changes on every rebuild — so a
# keychain ACL grant (永遠允許 on the claude-credentials read) can never stick and
# the authorization dialog reappears at every launch. Signing with the machine's
# Apple Development certificate anchors the requirement to Team ID + identifier,
# stable across rebuilds: authorize once, never asked again. Machines without the
# cert fall back to ad-hoc (today's behavior) with a visible warning.
DEV_SIGN_ID := $(shell security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -1 | awk '{print $$2}')

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

tests: ## Run swift test
	swift test

coverage: ## Run swift test with coverage + print line % vs the 80% bar (report-only, #25)
	@swift test --enable-code-coverage
	@PROF=$$(find .build -name 'default.profdata' -path '*codecov*' | head -1); \
	 if [ -z "$$PROF" ]; then echo "⚠ could not locate SPM coverage profdata"; exit 0; fi; \
	 BIN=$$(find "$$(dirname "$$(dirname "$$PROF")")" -maxdepth 1 -name '*.xctest' -type d | head -1); \
	 if [ -z "$$BIN" ]; then echo "⚠ could not locate .xctest next to $$PROF"; exit 0; fi; \
	 EXEC="$$BIN/Contents/MacOS/$$(basename "$$BIN" .xctest)"; \
	 if ! PCT=$$(xcrun llvm-cov export -summary-only "$$EXEC" -instr-profile "$$PROF" \
	   -ignore-filename-regex='\.build|Tests/|checkouts' \
	   | python3 -c 'import json,sys; print(round(json.load(sys.stdin)["data"][0]["totals"]["lines"]["percent"],2))'); then \
	   echo "⚠ coverage extraction failed (toolchain) — report-only"; exit 0; \
	 fi; \
	 echo "→ Line coverage (Sources/Logos, unit-only): $$PCT% (target 80%, report-only)"; \
	 echo "  note: the unit number undercounts the SwiftUI layer — view bodies run only under 'make hosted-tests'."

hosted-tests: ## Generate xcodeproj + run hosted (renderer+snapshot) + UI tests via xcodebuild (#25/#26)
	@command -v xcodegen >/dev/null || { echo "✗ xcodegen not installed (brew install xcodegen)"; exit 1; }
	xcodegen generate
	xcodebuild test -project $(APP_NAME).xcodeproj -scheme $(APP_NAME) \
		-destination 'platform=macOS' -allowProvisioningUpdates

build: ## Release build
	swift build -c release

bundle: build ## Build + assemble .app bundle (ad-hoc signed)
	@Tools/assemble-app.sh $(BUILD_DIR)/release $(APP_BUNDLE)
	@if [ -n "$(DEV_SIGN_ID)" ]; then \
		codesign --force --deep --sign "$(DEV_SIGN_ID)" $(APP_BUNDLE); \
		echo "✓ Bundle ready at $(APP_BUNDLE) (Apple Development $(DEV_SIGN_ID); keychain grants persist across rebuilds)"; \
	else \
		codesign --force --deep --sign - $(APP_BUNDLE); \
		echo "⚠ No Apple Development identity in keychain — ad-hoc signed; keychain authorization will NOT stick across rebuilds (#101)"; \
		echo "✓ Bundle ready at $(APP_BUNDLE) (ad-hoc, resource bundles embedded)"; \
	fi

run: bundle ## Build + bundle + open
	@open $(APP_BUNDLE)

smoke: bundle ## Build bundle + run headless smoke / E2E (Track A; launches the app, asserts the os.Logger lifecycle trail)
	@echo "→ Running headless smoke (LOGOS_SMOKE=1) against $(APP_BUNDLE)..."
	@LOGOS_SMOKE=1 swift test --filter LogosSmokeTests

install: bundle ## Build + bundle + install to /Applications (replaces existing)
	@if [ -d "$(INSTALL_PATH)" ]; then \
		echo "Removing existing $(INSTALL_PATH)..."; \
		rm -rf "$(INSTALL_PATH)"; \
	fi
	@cp -R $(APP_BUNDLE) $(INSTALL_PATH)
	@echo "✓ Installed at $(INSTALL_PATH)"
	@echo "  Launch via Spotlight (cmd+space → Logos) or Finder → Applications"

uninstall: ## Remove from /Applications
	@if [ -d "$(INSTALL_PATH)" ]; then \
		rm -rf "$(INSTALL_PATH)"; \
		echo "✓ Removed $(INSTALL_PATH)"; \
	else \
		echo "Not installed."; \
	fi

clean: ## Remove all build artifacts
	rm -rf $(BUILD_DIR)
	@echo "✓ Cleaned"

# --- The download (#175) ------------------------------------------------------

release-signed: ## Make the signed and notarized download in .build/packages (publishes nothing)
	@Tools/package-release.sh "$(DEVELOPER_ID)" "$(NOTARY_PROFILE)"

package-check: ## Make and check the download with a stand-in signature (CI; not for release)
	@Tools/package-release.sh --check

sign-check: ## Verify the signature of the app that "make bundle" made (a download is checked as it is made)
	@codesign --verify --verbose $(APP_BUNDLE) 2>&1
	@spctl --assess --type execute --verbose $(APP_BUNDLE) 2>&1 || true
