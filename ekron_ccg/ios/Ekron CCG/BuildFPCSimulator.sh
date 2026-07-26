#!/bin/bash

# Run Script build phase for the "Ekron CCG" Xcode target.
#
# Xcode itself only builds the placeholder SwiftUI shell (Ekron_CCGApp.swift/
# ContentView.swift) - the real game is ccg_sdl.lpr, compiled by FPC for
# -Tiphonesim (see build_ios_simulator.sh's history for why that's a distinct
# target from -Tios). This script runs *after* Xcode's own Sources/Frameworks/
# Resources phases (it's last in the target's build phase list), so it:
#   1. cross-compiles ccg_sdl.lpr with FPC
#   2. overwrites the Mach-O Xcode just linked (same path, same filename -
#      CFBundleExecutable in the auto-generated Info.plist already matches)
#      with the FPC-built one
#   3. drops the game's assets into the bundle Xcode is assembling
# Xcode code-signs the bundle automatically after this phase runs, so nothing
# here needs to touch codesign itself.
#
# Device builds (-Tios) aren't wired through Xcode yet; they still go through
# build_ios_macos.sh. This phase only acts for Simulator builds.

set -e

if [ "$PLATFORM_NAME" != "iphonesimulator" ]; then
    echo "Not building for iphonesimulator (PLATFORM_NAME=$PLATFORM_NAME) - skipping FPC/SDL2 build."
    exit 0
fi

PROJECTS_DIR="$SRCROOT/../../projects"
IOS_LIBS_DIR="$SRCROOT/../../ios-libs/aarch64-sim"
PROJECT_FILE="ccg_sdl.lpr"

# Everything this script compiles/links lands in here, never directly in
# $PROJECTS_DIR - lazbuild's native macOS build (ccg_sdl.lpi) links its own
# executable straight to $PROJECTS_DIR/ccg_sdl, and prior to this the two
# builds silently clobbered each other's output (this phase's own "clean
# up previous output" step even `rm -f`'d the native binary on every
# Simulator build, before this phase's *fresh* compile then overwrote it
# again with an iphonesimulator-tagged Mach-O at the same path).
BUILD_DIR="$PROJECTS_DIR/build-iphonesim"

CPU_TARGET="aarch64"
OS_TARGET="iphonesim"
IOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-17.0}"
SIM_SDK_PATH=$(xcrun --sdk iphonesimulator --show-sdk-path)
SIM_SDK_VERSION=$(xcrun --sdk iphonesimulator --show-sdk-version)

FPCSRC="${HOME}/fpcupdeluxe/fpcsrc"
# Built via: cd $FPCSRC/rtl && make all OS_TARGET=iphonesim CPU_TARGET=aarch64 \
#   FPC=<aarch64-darwin ppca64> CROSSOPT="-XR<simulator SDK>"
RTL_UNITS="${FPCSRC}/rtl/units/aarch64-iphonesim"
PKG="${FPCSRC}/packages"
# An array, not a single string: $SRCROOT ("ios/Ekron CCG") has a space in
# it, so a plain unquoted string would word-split mid-path and silently
# hand FPC a broken -Fu argument (this bit us during testing - "Fatal:
# Can't find unit SDL2" even though the unit was right there).
FPC_SIM_FU_ARGS=(
    "-Fu${RTL_UNITS}"
    "-Fu${PKG}/rtl-objpas/src"
    "-Fu${PKG}/rtl-objpas/src/inc"
    "-Fu${PKG}/rtl-extra/src"
    "-Fu${PKG}/rtl-extra/src/unix"
    "-Fi${PKG}/rtl-extra/src/bsd"
    "-Fi${PKG}/rtl-extra/src/darwin"
    "-Fi${PKG}/rtl-extra/src/inc"
    "-Fu${PKG}/rtl-generics/src"
    "-Fu${PKG}/fcl-base/src"
    "-Fu${PKG}/fcl-json/src"
    "-Fu${PKG}/fcl-web/src/base"
    "-Fu${PKG}/fcl-net/src"
    "-Fu${PKG}/fcl-db/src/base"
    "-Fu${PKG}/fcl-db/src/sqldb"
    "-Fu${PKG}/fcl-db/src/sqldb/mysql"
    "-Fu${PKG}/fcl-db/src/dbase"
    "-Fu${PKG}/mysql/src"
    "-Fu${PKG}/openssl/src"
    "-Fu${PKG}/paszlib/src"
    "-Fu${PKG}/hash/src"
    "-Fu${PKG}/regexpr/src"
    "-Fu${PKG}/opengles/src"
    "-Fu${PROJECTS_DIR}/../tools/SDL2-for-Pascal/units"
)

echo "--- Cleaning up previous FPC build output... ---"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

echo "--- Compiling Game Center Objective-C shim (Simulator)... ---"
# The "-simulator" suffix on -target matters: without it clang tags the
# object file for the device platform, which then fails to link against a
# simulator-tagged libSDL2.a with "building for iOS-simulator, but linking
# in object file built for iOS".
clang -c "${PROJECTS_DIR}/platformauth_ios_shim.m" -o platformauth_ios_shim_sim.o \
    -isysroot "${SIM_SDK_PATH}" \
    -target arm64-apple-ios${IOS_DEPLOYMENT_TARGET}-simulator \
    -fobjc-arc

echo "--- Compiling and linking for iOS Simulator ($CPU_TARGET)... ---"
# -Cn (compile only, no link): FPC's -Tiphonesim support always emits a
# hardcoded `-ios_simulator_version_min` linker flag, and newer Xcode `ld`
# rejects it outright. So instead of linking directly, let FPC write its
# link script (ppas.sh) and patch that one flag out before running it.
# -FU/-FE keep every compiled unit and the final linked executable inside
# $BUILD_DIR - -Fu"$PROJECTS_DIR" is what still lets the compiler find
# ccg_sdl.lpr's sibling .pas units there without writing anything back
# into that directory.
FPC_COMPILE_ARGS=(
    -MObjFPC -T${OS_TARGET} -P${CPU_TARGET}
    -Cn
    -O2 -Xs
    -FU"${BUILD_DIR}" -FE"${BUILD_DIR}"
    -Fu"${PROJECTS_DIR}"
    -XR"${SIM_SDK_PATH}"
    "${FPC_SIM_FU_ARGS[@]}"
    -Fl"${IOS_LIBS_DIR}"
    -k"${PWD}/platformauth_ios_shim_sim.o"
    -k-framework -kFoundation
    -k-framework -kUIKit
    -k-framework -kOpenGLES
    -k-framework -kAudioToolbox
    -k-framework -kCoreGraphics
    -k-framework -kCoreMotion
    -k-framework -kCoreAudio
    -k-framework -kCoreVideo
    -k-framework -kMetal
    -k-framework -kQuartzCore
    -k-framework -kImageIO
    -k-framework -kGameKit
    -k-framework -kAVFoundation
    -k-framework -kCoreBluetooth
    -k-framework -kCoreHaptics
    -k-framework -kGameController
    -k-framework -kCoreServices
    -k-lSDL2
    -k-lSDL2_image
    -k-lSDL2_ttf
    -k-lfreetype
    "${PROJECTS_DIR}/${PROJECT_FILE}"
)
fpc "${FPC_COMPILE_ARGS[@]}"

# On a fully cold compile (every unit rebuilt from scratch, ~10+ files
# assembled), FPC has been observed to finish compiling and exit 0 without
# ever writing ppas.sh - no error, just silently skips the link-script
# step. A second, now-cache-warm invocation of the exact same command only
# has to recompile ccg_sdl.lpr itself and reliably writes ppas.sh. Rerun
# once if it's missing rather than chasing the root cause in FPC itself.
if [ ! -f ppas.sh ]; then
    echo "--- ppas.sh missing after cold compile (known FPC quirk) - recompiling once more... ---"
    fpc "${FPC_COMPILE_ARGS[@]}"
fi

echo "--- Patching and running the link script (works around the ld flag FPC emits)... ---"
sed -i '' -E "s/-ios_simulator_version_min [0-9.]+/-platform_version ios-simulator ${IOS_DEPLOYMENT_TARGET} ${SIM_SDK_VERSION}/" ppas.sh
sh ppas.sh

echo "--- Installing FPC-built binary into the app bundle... ---"
BUNDLE_DIR="${BUILT_PRODUCTS_DIR}/${CONTENTS_FOLDER_PATH}"
rm -f "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_PATH}"
cp "${BUILD_DIR}/ccg_sdl" "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_PATH}"
chmod +x "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_PATH}"

echo "--- Copying game assets into the bundle... ---"
mkdir -p "${BUNDLE_DIR}/Assets"
cp -R "${PROJECTS_DIR}/assets/"* "${BUNDLE_DIR}/Assets/"
# assets.pk4 goes next to the executable, not under Assets/ - InitGamePK4
# looks for it relative to ParamStr(0), which on iOS's flat bundle layout
# is the bundle root.
if [ -f "${PROJECTS_DIR}/assets.pk4" ]; then
    cp "${PROJECTS_DIR}/assets.pk4" "${BUNDLE_DIR}/assets.pk4"
fi

echo "--- FPC/SDL2 Simulator build complete. ---"
