# Build output goes outside ~/Documents: iCloud adds extended attributes that break codesigning.
BUILD_DIR ?= $(TMPDIR)crick-routes-build
PY_ENV    ?= $(TMPDIR)crick-routes-venv
# Simulator to run on (name or UDID). List them with: xcrun simctl list devices available
SIM       ?= iPhone 17 Pro
APP_ID    := app.crickroutes.ios

.PHONY: help fixtures validate test-ios test test-app test-ui test-all build-ios run-ios run-device clips changes eval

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

# App-level tests run on the simulator. Parallel testing is off: it clones the simulator (GBs each).
# No diagnostics on failure: collecting a simulator sysdiagnose can stall a failing run for 10 minutes.
XCTEST = cd ios && rm -rf $(BUILD_DIR)/dd/Logs/Test && xcodebuild test -project CrickRoutes.xcodeproj -scheme CrickRoutes \
	  -destination 'platform=iOS Simulator,name=$(SIM)' -derivedDataPath $(BUILD_DIR)/dd -parallel-testing-enabled NO \
	  -collect-test-diagnostics never -quiet

test-app:            ## App unit tests (CrickRoutesTests, hosted in the app) on the simulator
	$(XCTEST) -only-testing:CrickRoutesTests

test-ui:             ## UI tests (CrickRoutesUITests, drive the real app) on the simulator
	$(XCTEST) -only-testing:CrickRoutesUITests

test-all: test test-app test-ui  ## Everything: contract, packages, app unit tests, UI tests

build-ios:           ## Build the iOS app for the simulator
	cd ios && xcodebuild -project CrickRoutes.xcodeproj -scheme CrickRoutes \
	  -destination 'platform=iOS Simulator,name=$(SIM)' -derivedDataPath $(BUILD_DIR)/dd build -quiet

run-ios: build-ios   ## Build, install and launch on the simulator (opens DeviceHub)
	xcrun simctl boot "$(SIM)" 2>/dev/null || true
	open -a /Applications/Xcode.app/Contents/Applications/DeviceHub.app || true
	xcrun simctl install "$(SIM)" $(BUILD_DIR)/dd/Build/Products/Debug-iphonesimulator/CrickRoutes.app
	xcrun simctl terminate "$(SIM)" $(APP_ID) 2>/dev/null || true
	xcrun simctl launch "$(SIM)" $(APP_ID)

DEVICE    ?= 00008150-001C1D543638C01C
TEAM      ?= DWUYVNLF2K

run-device:          ## Build, sign and install on the USB-connected iPhone (free team: reinstall every 7 days)
	cd ios && xcodebuild -project CrickRoutes.xcodeproj -scheme CrickRoutes -destination 'id=$(DEVICE)' \
	  -derivedDataPath $(BUILD_DIR)/device -allowProvisioningUpdates \
	  DEVELOPMENT_TEAM=$(TEAM) CODE_SIGN_STYLE=Automatic build -quiet
	xcrun devicectl device install app --device $(DEVICE) $(BUILD_DIR)/device/Build/Products/Debug-iphoneos/CrickRoutes.app
	xcrun devicectl device process launch --device $(DEVICE) $(APP_ID) || true

clips:               ## Add the synthetic test videos to the simulator's Photos library
	./ios/tools/make_test_clips.sh "$(SIM)"

# Accuracy against labelled clips (docs/ML.md §5). Local only: clips and their <clip>.labels.json
# stay outside git. Writes contract/config/accuracy.v1.json and the table in docs/ML.md §5.
eval:                ## Measure accuracy on labelled clips in CR_EVAL_DIR (Mac only; EVAL_SUMMARY="one founder clip")
	@test -n "$(CR_EVAL_DIR)" || { echo "Set CR_EVAL_DIR to the folder holding your clips and their .labels.json files (ml/eval/README.md)"; exit 1; }
	python3 -m unittest discover -s ml/eval -q
	cd ios/Packages/CRCore && swift run -c release --scratch-path $(BUILD_DIR)/crcore-release cr-eval --dir "$(CR_EVAL_DIR)" $(if $(EVAL_SUMMARY),--summary "$(EVAL_SUMMARY)")

changes:             ## What changed recently (commits + tags)
	@git log --oneline --decorate -20
