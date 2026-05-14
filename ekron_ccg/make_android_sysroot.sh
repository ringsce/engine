#!/bin/bash
set -e

if [[ -z "$ANDROID_NDK" ]]; then
    echo "Set ANDROID_NDK environment variable first!"
    exit 1
fi

ROOT=$(pwd)/sysroots
mkdir -p "$ROOT"

echo "Preparing Android ARM64 sysroot..."

ANDROID_SYSROOT="$ANDROID_NDK/toolchains/llvm/prebuilt/darwin-x86_64/sysroot"

if [[ ! -d "$ANDROID_SYSROOT" ]]; then
    echo "Android sysroot not found!"
    exit 1
fi

cp -R "$ANDROID_SYSROOT" "$ROOT/android_sysroot"

echo "Android sysroot ready at $ROOT/android_sysroot"
