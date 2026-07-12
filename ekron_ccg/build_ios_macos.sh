#!/bin/bash

# Everything below is relative to projects/ (ccg_sdl.lpr, platformauth_ios_shim.m, assets/).
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/projects" || exit 1

# --- Configuration Variables ---

# The name of your FPC project file (.lpr)
PROJECT_FILE="ccg_sdl.lpr"
# The name of the final executable (must match the .lpr name by default)
EXECUTABLE_NAME="ccg_sdl"
# Static SDL2/SDL2_image/SDL2_ttf libs for aarch64 iOS, built from upstream
# source via CMake (SDL2 2.30.3, SDL_image 2.8.12 with the stb backend -
# PNG/JPG only, SDL_ttf 2.24.0 without harfbuzz). libSDL2_ttf.a doesn't
# bundle freetype, so it's linked separately (-k-lfreetype below).
SDL_LIB_DIR="../ios-libs/aarch64"
# The directory containing your game assets (cards, fonts, etc.)
ASSETS_DIR="assets" 
# Unique bundle identifier for your app (e.g., com.mycompany.cardgame)
BUNDLE_ID="com.pedro.ccg_sdl"
# Name of the final .app bundle
APP_BUNDLE_NAME="${EXECUTABLE_NAME}.app"

# --- Code Signing Identity ---
# To find your identity, run: security find-identity -p codesigning
# Example: "Apple Development: Pedro (XXXXXXXXXX)"
CODE_SIGN_IDENTITY="Apple Development: Your Name (XXXXXXXXXX)"

# --- Target Architecture (aarch64 is for physical devices) ---
CPU_TARGET="aarch64"
# `-Tios` is FPC's real iOS OS target - distinct from `-Tdarwin`, which tags
# the object code as macOS even with an iOS syslibroot pointed at it, and
# then won't link against iOS-tagged frameworks ("incompatible platforms:
# iOS - macOS"). `-Tios` tags things correctly and finds the SDK itself.
OS_TARGET="ios"
IOS_DEPLOYMENT_TARGET="17.0"  # matches IPHONEOS_DEPLOYMENT_TARGET in ios/Ekron CCG.xcodeproj
IOS_SDK_PATH=$(xcrun --sdk iphoneos --show-sdk-path)

# Prebuilt FPC unit search paths for the -Tios target (fpcupdeluxe install),
# plus the vendored SDL2 Pascal units.
FPC_IOS_UNITS="${HOME}/fpcupdeluxe/fpc/units/aarch64-ios"
FPC_IOS_FU_ARGS="-Fu${FPC_IOS_UNITS}/rtl -Fu${FPC_IOS_UNITS}/rtl-objpas -Fu${FPC_IOS_UNITS}/rtl-extra -Fu${FPC_IOS_UNITS}/rtl-generics -Fu${FPC_IOS_UNITS}/fcl-base -Fu${FPC_IOS_UNITS}/fcl-json -Fu${FPC_IOS_UNITS}/fcl-web -Fu${FPC_IOS_UNITS}/fcl-net -Fu${FPC_IOS_UNITS}/fcl-db -Fu${FPC_IOS_UNITS}/openssl -Fu${FPC_IOS_UNITS}/paszlib -Fu${FPC_IOS_UNITS}/hash -Fu${FPC_IOS_UNITS}/regexpr -Fu${FPC_IOS_UNITS}/opengles -Fu${FPC_IOS_UNITS}/mysql -Fu${HOME}/fpcupdeluxe/fpcsrc/packages/fcl-net/src -Fu../tools/SDL2-for-Pascal/units"

# --- Cleanup and Setup ---
echo "--- 1. Cleaning up previous build... ---"
rm -rf "$APP_BUNDLE_NAME"
rm -f "$EXECUTABLE_NAME"

# --- 1b. Compile the Game Center Objective-C shim ---
# GKLocalPlayer.authenticateHandler takes a block, and FPC's Objective-C
# block support isn't reliable enough to lean on, so the block lives in
# native Objective-C here, compiled with clang and linked in below.
# See projects/platformauth_ios_shim.m / projects/platformauth_ios.inc.
echo "--- 1b. Compiling Game Center Objective-C shim... ---"
clang -c platformauth_ios_shim.m -o platformauth_ios_shim.o \
    -isysroot "${IOS_SDK_PATH}" \
    -target arm64-apple-ios${IOS_DEPLOYMENT_TARGET} \
    -fobjc-arc
if [ $? -ne 0 ]; then
    echo "Objective-C shim compilation failed!"
    exit 1
fi

# --- 2. FPC Compilation and Linking ---
echo "--- 2. Compiling and linking for iOS ($CPU_TARGET)... ---"

# tools/SDL2-for-Pascal's iOS support was never finished upstream - it
# unconditionally pulled in the macOS-only Cocoa binding, didn't
# distinguish IOS from plain macOS DARWIN when picking the video driver,
# and the UIKit driver path referenced `UIWindow`/`GLuint` types it never
# actually defined. Fixed directly in sdl2.pas/sdlsyswm.inc: `GLuint` now
# comes from the prebuilt `opengles` package, and `UIWindow` is an opaque
# `Pointer` placeholder (fine since this app never calls
# SDL_GetWindowWMInfo, the only thing that field is for).

# -T/-P set the target OS/CPU, -Fl adds the SDL library path, -WP sets the
# minimum iOS version. -k passes options straight to ld - it wants flags
# like -framework and -syslibroot as two separate tokens, not "-flag=value"
# (ld chokes on the "=" form).

fpc -MObjFPC -T${OS_TARGET} -P${CPU_TARGET} \
    -WP${IOS_DEPLOYMENT_TARGET} \
    -O2 -Xs -Fu. \
    -XR"${IOS_SDK_PATH}" \
    ${FPC_IOS_FU_ARGS} \
    -Fl${SDL_LIB_DIR} \
    -k${PWD}/platformauth_ios_shim.o \
    -k-framework -kFoundation \
    -k-framework -kUIKit \
    -k-framework -kOpenGLES \
    -k-framework -kAudioToolbox \
    -k-framework -kCoreGraphics \
    -k-framework -kCoreMotion \
    -k-framework -kCoreAudio \
    -k-framework -kCoreVideo \
    -k-framework -kMetal \
    -k-framework -kQuartzCore \
    -k-framework -kImageIO \
    -k-framework -kGameKit \
    -k-framework -kAVFoundation \
    -k-framework -kCoreBluetooth \
    -k-framework -kCoreHaptics \
    -k-framework -kGameController \
    -k-framework -kCoreServices \
    -k-lSDL2 \
    -k-lSDL2_image \
    -k-lSDL2_ttf \
    -k-lfreetype \
    -k-ld_classic \
    "${PROJECT_FILE}"

if [ $? -ne 0 ]; then
    echo "FPC Compilation failed!"
    exit 1
fi

echo "Executable created: ${EXECUTABLE_NAME}"

# --- 3. Create .app Bundle Structure ---
echo "--- 3. Creating .app bundle structure... ---"
mkdir -p "$APP_BUNDLE_NAME"
mkdir -p "$APP_BUNDLE_NAME/Contents" # macOS app structure (not strictly required for iOS, but good practice)
mkdir -p "$APP_BUNDLE_NAME/Assets"   # Where we put assets

# Move executable to root of the .app bundle (or Contents/MacOS for desktop structure)
mv "$EXECUTABLE_NAME" "$APP_BUNDLE_NAME"

# Copy Assets (Card images, fonts, etc.)
cp -R "${ASSETS_DIR}"/* "$APP_BUNDLE_NAME/Assets/"

# --- 4. Generate Info.plist ---
echo "--- 4. Generating Info.plist... ---"
cat > "${APP_BUNDLE_NAME}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${EXECUTABLE_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleDisplayName</key>
    <string>CardGame</string>
    <key>LSRequiresIPhoneOS</key>
    <true/>
    <key>UILaunchStoryboardName</key>
    <string>LaunchScreen</string>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationPortrait</string>
    </array>
</dict>
</plist>
EOF

# --- 5. Code Signing ---
echo "--- 5. Code signing executable and bundle... ---"
# Sign the executable binary
codesign --force --verbose --deep --sign "${CODE_SIGN_IDENTITY}" "${APP_BUNDLE_NAME}/${EXECUTABLE_NAME}"

# Sign the entire application bundle
codesign --force --verbose --sign "${CODE_SIGN_IDENTITY}" "${APP_BUNDLE_NAME}"

if [ $? -ne 0 ]; then
    echo "Code signing failed! Check your CODE_SIGN_IDENTITY."
    exit 1
fi

echo "--- Build successful! ---"
echo "The iOS application bundle is located at: ${APP_BUNDLE_NAME}"
echo "You can now use Xcode/ios-deploy to install this app to a device."