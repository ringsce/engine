#!/bin/bash
set -e

ROOT=$(pwd)/sysroots
mkdir -p "$ROOT"

echo "Extracting iOS SDK from Xcode..."
IOS_SDK=$(xcodebuild -showsdks | grep iphoneos | awk '{print $2}')

if [[ -z "$IOS_SDK" ]]; then
    echo "ERROR: Cannot find iOS SDK!"
    exit 1
fi

SDK_PATH="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/${IOS_SDK}.sdk"

if [[ ! -d "$SDK_PATH" ]]; then
    echo "ERROR: SDK folder not found: $SDK_PATH"
    exit 1
fi

cp -R "$SDK_PATH" "$ROOT/ios_sdk"

echo "iOS sysroot ready at $ROOT/ios_sdk"
