# Developer commands. Uses the full Xcode toolchain even when `xcode-select` points at the
# Command Line Tools.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

SIMULATOR ?= iPhone 18 Pro
# The hardware UDID of your iPhone, for `make device`.
DEVICE ?=
DESTINATION := platform=iOS Simulator,name=$(SIMULATOR),OS=27.3
XCODEBUILD := xcodebuild -project TvTracker.xcodeproj -scheme TvTracker -destination '$(DESTINATION)' -derivedDataPath build/DerivedData
SOURCES := TvTracker TvTrackerWidgets TvTrackerUITests Packages/TrackerKit/Sources Packages/TrackerKit/Tests Packages/TrackerKit/Package.swift Tools

.PHONY: device build build-mac build-release test test-unit test-ui media lint format clean

build:
	$(XCODEBUILD) build

## Builds, signs, installs, and opens the app on your iPhone, by cable or on the same network.
device:
	@test -n "$(DEVICE)" || { echo 'Set DEVICE to the UDID of your iPhone: make device DEVICE=<udid>'; exit 1; }
	xcodebuild -project TvTracker.xcodeproj -scheme TvTracker -destination 'platform=iOS,id=$(DEVICE)' \
		-derivedDataPath build/DerivedDataDevice -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
	xcrun devicectl device install app --device '$(DEVICE)' build/DerivedDataDevice/Build/Products/Debug-iphoneos/TvTracker.app
	xcrun devicectl device process launch --device '$(DEVICE)' com.trevor.TvTracker

## Builds the Mac Catalyst app without signing, which is enough to check that the code compiles.
build-mac:
	xcodebuild -project TvTracker.xcodeproj -scheme TvTracker -destination 'platform=macOS,variant=Mac Catalyst' \
		-derivedDataPath build/DerivedDataMac CODE_SIGNING_ALLOWED=NO build

## Builds the Release configuration, which excludes the debug-only developer menu and sample data.
build-release:
	xcodebuild -project TvTracker.xcodeproj -scheme TvTracker -configuration Release \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedDataRelease \
		CODE_SIGNING_ALLOWED=NO build

## Runs the whole test plan (unit + UI tests) on the simulator.
test:
	$(XCODEBUILD) test

## Runs the TrackerKit unit tests on the Mac, which takes a few seconds.
test-unit:
	cd Packages/TrackerKit && swift test

test-ui:
	$(XCODEBUILD) test -only-testing:TvTrackerUITests

## Makes the README images in docs/media and the App Store screenshots in build/marketing.
## Runs the screenshot tour in light and dark mode first. Add MEDIA_ARGS=--skip-capture to reuse the last run.
media:
	xcrun swift Tools/Marketing/MakeMedia.swift $(MEDIA_ARGS)

lint:
	xcrun swift-format lint --recursive --strict $(SOURCES)

format:
	xcrun swift-format format --in-place --recursive $(SOURCES)

clean:
	rm -rf build Packages/TrackerKit/.build
