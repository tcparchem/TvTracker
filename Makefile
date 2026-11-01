# Developer commands. Uses the full Xcode toolchain even when `xcode-select` points at the
# Command Line Tools.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

SIMULATOR ?= iPhone 18 Pro
DESTINATION := platform=iOS Simulator,name=$(SIMULATOR),OS=27.2
XCODEBUILD := xcodebuild -project TvTracker.xcodeproj -scheme TvTracker -destination '$(DESTINATION)' -derivedDataPath build/DerivedData
SOURCES := TvTracker TvTrackerUITests Packages/TrackerKit/Sources Packages/TrackerKit/Tests Packages/TrackerKit/Package.swift

.PHONY: build test test-unit test-ui lint format clean

build:
	$(XCODEBUILD) build

## Runs the whole test plan (unit + UI tests) on the simulator.
test:
	$(XCODEBUILD) test

## Runs the TrackerKit unit tests on the Mac, which takes a few seconds.
test-unit:
	cd Packages/TrackerKit && swift test

test-ui:
	$(XCODEBUILD) test -only-testing:TvTrackerUITests

lint:
	xcrun swift-format lint --recursive --strict $(SOURCES)

format:
	xcrun swift-format format --in-place --recursive $(SOURCES)

clean:
	rm -rf build Packages/TrackerKit/.build
