#!/bin/bash

# Builds Ekron CCG for a booted-or-bootable iOS Simulator via xcodebuild.
# Shared by `make ios-sim` and the CMake `ccg_ios_sim` target so the
# simulator-ID lookup isn't duplicated (and re-broken) in two build systems.
#
# Usage: ./ios_sim_build.sh ["Simulator Name"]
# Defaults to "iPhone 17 Pro" if no name is given.

set -e
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SIMULATOR_NAME="${1:-iPhone 17 Pro}"

SIM_ID=$(xcrun simctl list devices available | grep "$SIMULATOR_NAME" | head -1 | sed -E 's/.*\(([0-9A-F-]+)\).*/\1/')
if [ -z "$SIM_ID" ]; then
    echo "No available simulator matching '$SIMULATOR_NAME' - run 'xcrun simctl list devices available' and pass a different name." >&2
    exit 1
fi

echo "Building for simulator: $SIMULATOR_NAME ($SIM_ID)"
xcodebuild -project "ios/Ekron CCG/Ekron CCG.xcodeproj" -scheme "Ekron CCG" \
    -destination "platform=iOS Simulator,id=$SIM_ID" \
    -configuration Debug build
