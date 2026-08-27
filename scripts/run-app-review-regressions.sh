#!/bin/sh
set -eu

project_root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
derived_data=${WALLCAST_DERIVED_DATA:-/tmp/wallcast-app-review-regressions}
app_path="$derived_data/Build/Products/Debug/WallCast.app"
test_bundle="$app_path/Contents/PlugIns/WallCastTests.xctest"
test_frameworks="$test_bundle/Contents/Frameworks"

cd "$project_root"

xcodebuild build-for-testing \
  -project WallCast.xcodeproj \
  -scheme WallCast-UnitTests \
  -destination 'platform=macOS' \
  -derivedDataPath "$derived_data"

mkdir -p "$test_frameworks"
ln -sf "$app_path/Contents/MacOS/WallCast.debug.dylib" "$test_frameworks/WallCast.debug.dylib"
ln -sf "$app_path/Contents/Frameworks/libXCTestSwiftSupport.dylib" "$test_frameworks/libXCTestSwiftSupport.dylib"

xcrun xctest \
  -XCTest WallCastTests.PrivacyAndProductClaimTests \
  "$test_bundle"
