#!/bin/bash

# --- Configuration Variables ---

# The name of your FPC project file (.lpr)
PROJECT_FILE="ccg_sdl.lpr"
# The name of the final executable (must match the .lpr name by default)
EXECUTABLE_NAME="ccg_sdl"
# The path where your SDL static libraries are located (e.g., from fpcupdeluxe or manually built)
# IMPORTANT: These must be compiled for aarch64 (iOS)
SDL_LIB_DIR="/path/to/your/SDL2/aarch64/libs" 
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
OS_TARGET="darwin"
# Find the path to the current iOS SDK (e.g., iPhoneOS17.0)
IOS_SDK_PATH=$(xcrun --sdk iphoneos --show-sdk-path)

# --- Cleanup and Setup ---
echo "--- 1. Cleaning up previous build... ---"
rm -rf "$APP_BUNDLE_NAME"
rm -f "$EXECUTABLE_NAME"

# --- 2. FPC Compilation and Linking ---
echo "--- 2. Compiling and linking for iOS ($CPU_TARGET)... ---"

# Note on FPC flags:
# -T and -P define the target OS/CPU.
# -Fl adds the SDL library path.
# -k instructs FPC to pass linker options.
# -k-arch=... ensures the linker targets the specific architecture.
# -k-syslibroot=... points the linker to the iOS SDK for required frameworks (UIKit, Foundation).
# -k-framework=... explicitly links required system frameworks.

fpc -MObjFPC -T${OS_TARGET} -P${CPU_TARGET} \
    -O2 -Xs -Fu. \
    -Fl${SDL_LIB_DIR} \
    -k-arch=${CPU_TARGET} \
    -k-syslibroot=${IOS_SDK_PATH} \
    -k-framework=Foundation \
    -k-framework=UIKit \
    -k-framework=OpenGLES \
    -k-framework=AudioToolbox \
    -k-framework=CoreGraphics \
    -k-framework=CoreMotion \
    -k-framework=CoreAudio \
    -k-framework=CoreVideo \
    -k-framework=Metal \
    -k-framework=QuartzCore \
    -k-framework=ImageIO \
    -k-lSDL2 \
    -k-lSDL2_image \
    -k-lSDL2_ttf \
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