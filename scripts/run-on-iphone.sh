#!/bin/bash
# Build, install and start the app on a paired iPhone: scripts/run-on-iphone.sh <device-id> [app arguments]
set -euo pipefail
cd "$(dirname "$0")/.."
device="${1:?device id required (xcrun devicectl list devices)}"
shift
derived="${DERIVED_DATA:-build/DerivedData}"
xcodegen generate --quiet
xcodebuild -project Xremote.xcodeproj -scheme Xremote -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath "$derived" -allowProvisioningUpdates -quiet build
xcrun devicectl device install app --device "$device" "$derived/Build/Products/Debug-iphoneos/Xremote.app" | tail -2
xcrun devicectl device process launch --console --terminate-existing --device "$device" -- vn.xox.xremote.ios "$@"
