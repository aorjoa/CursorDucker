APP_NAME := CursorDucker
SCHEME := CursorDucker
PROJECT := CursorDucker.xcodeproj
DERIVED_DATA := build
BUILT_APP := $(DERIVED_DATA)/Build/Products/Release/$(APP_NAME).app
INSTALL_DIR ?= /Applications
INSTALLED_APP := $(INSTALL_DIR)/$(APP_NAME).app
DESTINATION := platform=macOS,arch=arm64

.PHONY: help generate build test screenshots quit install reinstall uninstall run clean

help:
	@echo "CursorDucker Makefile targets:"
	@echo "  make reinstall    Quit app, rebuild Release, replace $(INSTALLED_APP), and launch"
	@echo "  make install      Rebuild Release and install to $(INSTALLED_APP)"
	@echo "  make build        Generate Xcode project and build Release app"
	@echo "  make test         Run CursorDuckerCore unit tests and AppKit integration tests"
	@echo "  make screenshots  Regenerate Retina README images in docs/images/"
	@echo "  make run          Launch installed app (or local Release build)"
	@echo "  make quit         Quit running $(APP_NAME)"
	@echo "  make uninstall    Quit and remove $(INSTALLED_APP)"
	@echo "  make clean        Remove build artifacts"

generate:
	xcodegen generate

build: generate
	xcodebuild build \
		-project $(PROJECT) \
		-scheme $(SCHEME) \
		-configuration Release \
		-destination '$(DESTINATION)' \
		-derivedDataPath $(DERIVED_DATA) \
		-quiet

test: generate
	swift test --package-path Packages/CursorDuckerCore
	xcodebuild test \
		-project $(PROJECT) \
		-scheme $(SCHEME) \
		-destination '$(DESTINATION)' \
		-quiet

screenshots: generate
	@mkdir -p docs/images
	@TEST_RUNNER_GENERATE_README_IMAGES=1 xcodebuild test \
		-project $(PROJECT) \
		-scheme $(SCHEME) \
		-destination '$(DESTINATION)' \
		-only-testing:CursorDuckerAppTests/ReadmeScreenshotGeneratorTests \
		-quiet
	@cp "$(HOME)/Library/Containers/com.cursorducker.app/Data/tmp/CursorDuckerReadmeImages/"*.png docs/images/
	@echo "Updated README screenshots in docs/images/"

quit:
	@if pgrep -x "$(APP_NAME)" >/dev/null 2>&1; then \
		echo "Quitting $(APP_NAME)..."; \
		osascript -e 'tell application "$(APP_NAME)" to quit' >/dev/null 2>&1 || true; \
		sleep 0.4; \
		pkill -x "$(APP_NAME)" >/dev/null 2>&1 || true; \
		sleep 0.2; \
	fi

install: build
	@echo "Installing $(BUILT_APP) -> $(INSTALLED_APP)"
	@rm -rf "$(INSTALLED_APP)"
	@ditto "$(BUILT_APP)" "$(INSTALLED_APP)"
	@echo "Installed $(INSTALLED_APP)"

reinstall: quit install
	@echo "Launching $(INSTALLED_APP)..."
	@open "$(INSTALLED_APP)"

uninstall: quit
	@echo "Removing $(INSTALLED_APP)..."
	@rm -rf "$(INSTALLED_APP)"
	@echo "Uninstalled $(APP_NAME)"

run:
	@if [ -d "$(INSTALLED_APP)" ]; then \
		open "$(INSTALLED_APP)"; \
	elif [ -d "$(BUILT_APP)" ]; then \
		open "$(BUILT_APP)"; \
	else \
		echo "App not built yet. Run 'make reinstall' or 'make build' first." >&2; \
		exit 1; \
	fi

clean:
	rm -rf $(DERIVED_DATA) Packages/CursorDuckerCore/.build
