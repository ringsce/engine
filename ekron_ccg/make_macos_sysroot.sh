#!/bin/bash
set -e

ROOT=$(pwd)/sysroots
mkdir -p "$ROOT"

# =======================================
# macOS SDK extraction
# =======================================

echo "Extracting macOS SDK..."
mkdir -p "$ROOT/macos_sdk"

if [[ ! -f Xcode.xip ]]; then
    echo "Place Xcode.xip in this directory first!"
    exit 1
fi

# Extract Xcode.xip
xar -xf Xcode.xip
tar -xf Content

SDK=$(find . -name "MacOSX*.sdk" -type d | head -1)

if [[ -z "$SDK" ]]; then
    echo "ERROR: No SDK found in Xcode.xip!"
    exit 1
fi

cp -R "$SDK" "$ROOT/macos_sdk/"

echo "macOS SDK ready at $ROOT/macos_sdk/$SDK"
