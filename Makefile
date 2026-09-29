# Build output goes outside ~/Documents: iCloud adds extended attributes that break codesigning.
BUILD_DIR ?= $(TMPDIR)crick-routes-build
PY_ENV    ?= $(TMPDIR)crick-routes-venv

.PHONY: fixtures validate test-ios test

fixtures:            ## Regenerate contract fixtures (deterministic)
	python3 contract/tools/generate_fixtures.py

$(PY_ENV):
	python3 -m venv $(PY_ENV) && $(PY_ENV)/bin/pip install -q -r contract/tools/requirements.txt

validate: $(PY_ENV)  ## Validate fixtures + configs against the schemas
	$(PY_ENV)/bin/python contract/tools/validate.py

test-ios:            ## Run CRCore Swift package tests
	cd ios/Packages/CRCore && swift test --scratch-path $(BUILD_DIR)/crcore

test: validate test-ios
