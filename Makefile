# Build output goes outside ~/Documents: iCloud adds extended attributes that break codesigning.
BUILD_DIR ?= $(TMPDIR)crick-routes-build
PY_ENV    ?= $(TMPDIR)crick-routes-venv
# Simulator to run on (name or UDID). List them with: xcrun simctl list devices available
SIM       ?= iPhone 18 Pro
APP_ID    := app.crickroutes.ios

.PHONY: help fixtures validate test-ios test build-ios run-ios clips changes

help:                ## Show available commands
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed 's/:.*##/ —/'

fixtures:            ## Regenerate contract fixtures (deterministic)
	python3 contract/tools/generate_fixtures.py

$(PY_ENV):
	python3 -m venv $(PY_ENV) && $(PY_ENV)/bin/pip install -q -r contract/tools/requirements.txt

validate: $(PY_ENV)  ## Validate fixtures + configs against the schemas
	$(PY_ENV)/bin/python contract/tools/validate.py

test-ios:            ## Run all Swift package tests
	cd ios/Packages/CRCore && swift test --scratch-path $(BUILD_DIR)/crcore

test: validate test-ios  ## Everything: contract validation + Swift tests

build-ios:           ## Build the iOS app for the simulator
	cd ios && xcodebuild -project CrickRoutes.xcodeproj -scheme CrickRoutes \
	  -destination 'platform=iOS Simulator,name=$(SIM)' -derivedDataPath $(BUILD_DIR)/dd build -quiet

run-ios: build-ios   ## Build, install and launch on the simulator (opens DeviceHub)
	xcrun simctl boot "$(SIM)" 2>/dev/null || true
	open -a /Applications/Xcode.app/Contents/Applications/DeviceHub.app || true
	xcrun simctl install "$(SIM)" $(BUILD_DIR)/dd/Build/Products/Debug-iphonesimulator/CrickRoutes.app
	xcrun simctl terminate "$(SIM)" $(APP_ID) 2>/dev/null || true
	xcrun simctl launch "$(SIM)" $(APP_ID)

clips:               ## Add the synthetic test videos to the simulator's Photos library
	./ios/tools/make_test_clips.sh "$(SIM)"

changes:             ## What changed recently (commits + tags)
	@git log --oneline --decorate -20
