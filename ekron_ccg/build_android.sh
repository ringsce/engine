#!/bin/bash

# --- Configuration ---
# ⚠️ YOU MUST CUSTOMIZE THESE VALUES ⚠️

# Your Project and Game Info
FPC_PROJECT="ccg_sdl.lpr"
APP_NAME="CardGameSDL"
BUNDLE_ID="com.pedro.cardgame"
ASSETS_DIR="assets"
OUTPUT_APK_NAME="${APP_NAME}.apk"

# Android Versions and Tools
SDK_VERSION="34"        # Target Android API Level
BUILD_TOOLS_VERSION="34.0.0"
NDK_VERSION="26.1.10909125" # Latest known good NDK
FPC_TARGET_CPU="aarch64"
FPC_TARGET_OS="android"
SDL_LIB_DIR="./android-libs/${FPC_TARGET_CPU}" # Directory for precompiled SDL static libraries (e.g., libSDL2.a)

# Key Signing Info (Required for APK installation)
KEYSTORE_PATH="debug.keystore"
KEY_ALIAS="androiddebugkey"
KEY_PASS="android"
STORE_PASS="android"

# --- Setup Paths (Relative to script execution) ---
ANDROID_ROOT="$PWD/android-env"
ANDROID_SDK="$ANDROID_ROOT/sdk"
ANDROID_NDK="$ANDROID_SDK/ndk/${NDK_VERSION}"
BUILD_DIR="$PWD/android-build"
FPC_SRC_LOCAL="$ANDROID_ROOT/fpcsrc"

# --- Environment Setup (Crucial for Android tools) ---
export PATH="$PATH:$ANDROID_SDK/platform-tools"
export PATH="$PATH:$ANDROID_SDK/build-tools/${BUILD_TOOLS_VERSION}"

# Set up OS-specific environment variables
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS Specific - detect architecture
    ARCH=$(uname -m)
    if [[ "$ARCH" == "arm64" ]]; then
        # Apple Silicon
        TOOLS_ZIP="commandlinetools-mac-11076708_latest.zip"
        NDK_PREBUILT_DIR="darwin-x86_64"  # NDK still uses x86_64 binaries (Rosetta)
    else
        # Intel Mac
        TOOLS_ZIP="commandlinetools-mac-11076708_latest.zip"
        NDK_PREBUILT_DIR="darwin-x86_64"
    fi
    FPC_COMPILER_HOST_OS="i386-darwin"
    # Try local FPC source first, then system location, then fpcupdeluxe
    if [ -d "$FPC_SRC_LOCAL" ]; then
        FPC_SRC="$FPC_SRC_LOCAL"
    elif [ -d "$HOME/fpcupdeluxe/fpcsrc" ]; then
        FPC_SRC="$HOME/fpcupdeluxe/fpcsrc"
    elif [ -d "/usr/local/share/fpcsrc" ]; then
        FPC_SRC="/usr/local/share/fpcsrc"
    else
        FPC_SRC="$FPC_SRC_LOCAL"
    fi
elif [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" || "$OSTYPE" == "win32" ]]; then
    # Windows Specific
    TOOLS_ZIP="commandlinetools-win-11076708_latest.zip"
    ARCH=$(uname -m)
    if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
        # Windows ARM64
        NDK_PREBUILT_DIR="windows-x86_64"  # NDK uses x86_64 binaries via emulation
    else
        # Windows x86_64
        NDK_PREBUILT_DIR="windows-x86_64"
    fi
    FPC_COMPILER_HOST_OS="x86_64-win64"
    # Try local FPC source first, then common Windows locations
    if [ -d "$FPC_SRC_LOCAL" ]; then
        FPC_SRC="$FPC_SRC_LOCAL"
    elif [ -d "/c/lazarus/fpc" ]; then
        FPC_SRC="/c/lazarus/fpc"
    elif [ -d "$PROGRAMFILES/FPC/fpcsrc" ]; then
        FPC_SRC="$PROGRAMFILES/FPC/fpcsrc"
    else
        FPC_SRC="$FPC_SRC_LOCAL"
    fi
else
    # Linux Specific - detect architecture
    ARCH=$(uname -m)
    if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
        # Linux ARM64
        TOOLS_ZIP="commandlinetools-linux-11076708_latest.zip"
        NDK_PREBUILT_DIR="linux-x86_64"  # NDK prefers x86_64 binaries even on ARM64
    else
        # Linux x86_64
        TOOLS_ZIP="commandlinetools-linux-11076708_latest.zip"
        NDK_PREBUILT_DIR="linux-x86_64"
    fi
    FPC_COMPILER_HOST_OS="x86_64-linux"
    # Try local FPC source first, then system location
    if [ -d "$FPC_SRC_LOCAL" ]; then
        FPC_SRC="$FPC_SRC_LOCAL"
    elif [ -d "/usr/share/fpcsrc" ]; then
        FPC_SRC="/usr/share/fpcsrc"
    else
        FPC_SRC="$FPC_SRC_LOCAL"
    fi
fi

# Path to the NDK linker/compiler wrappers
NDK_BIN="$ANDROID_NDK/toolchains/llvm/prebuilt/${NDK_PREBUILT_DIR}/bin"
export PATH="$PATH:$NDK_BIN"

# --- Helper Functions ---

# Function to download and extract using curl or wget
download_and_extract() {
    URL="$1"
    DEST_FILE="$2"
    DEST_DIR="$3"
    echo "Downloading $URL..."
    
    # Use curl with proper flags to follow redirects and handle errors
    if command -v curl >/dev/null 2>&1; then
        curl -L -f -o "$DEST_FILE" "$URL"
        DOWNLOAD_STATUS=$?
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$DEST_FILE" "$URL"
        DOWNLOAD_STATUS=$?
    else
        echo "Error: Neither curl nor wget found. Please install one."
        exit 1
    fi
    
    if [ $DOWNLOAD_STATUS -ne 0 ]; then
        echo "Error: Download failed. Please check the URL or your internet connection."
        echo "URL attempted: $URL"
        exit 1
    fi
    
    # Verify it's a valid zip file
    if ! file "$DEST_FILE" | grep -q "Zip archive"; then
        echo "Error: Downloaded file is not a valid ZIP archive."
        echo "This might be an HTML error page. Contents:"
        head -20 "$DEST_FILE"
        rm "$DEST_FILE"
        exit 1
    fi
    
    echo "Extracting to $DEST_DIR..."
    unzip -q "$DEST_FILE" -d "$DEST_DIR"
    rm "$DEST_FILE"
}

# --- SCRIPT START ---
echo "=================================================="
echo "Free Pascal/SDL2 Android Build Script"
echo "Target: $FPC_TARGET_OS ($FPC_TARGET_CPU)"
echo "Host OS: $(uname -s) ($(uname -m))"
echo "=================================================="

# Check for Java
echo "--- Checking Prerequisites ---"
if ! command -v java >/dev/null 2>&1; then
    echo "❌ Error: Java is not installed or not in PATH"
    echo ""
    echo "Android SDK tools require Java. Please install Java:"
    echo ""
    if [[ "$OSTYPE" == "darwin"* ]]; then
        echo "Option 1 - Install via Homebrew (recommended):"
        echo "  brew install openjdk@17"
        echo "  sudo ln -sfn /usr/local/opt/openjdk@17/libexec/openjdk.jdk /Library/Java/JavaVirtualMachines/openjdk-17.jdk"
        echo ""
        echo "Option 2 - Download from Oracle or Adoptium:"
        echo "  https://adoptium.net/temurin/releases/"
    elif [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" || "$OSTYPE" == "win32" ]]; then
        echo "Download and install from:"
        echo "  https://adoptium.net/temurin/releases/?os=windows"
        echo ""
        echo "Or use winget:"
        echo "  winget install EclipseAdoptium.Temurin.17.JDK"
    else
        echo "Install via package manager:"
        echo "  sudo apt install openjdk-17-jdk  # Ubuntu/Debian"
        echo "  sudo dnf install java-17-openjdk  # Fedora"
        echo "  sudo yum install java-17-openjdk  # CentOS/RHEL"
        echo "  sudo pacman -S jdk17-openjdk      # Arch Linux"
    fi
    echo ""
    exit 1
fi

JAVA_VERSION=$(java -version 2>&1 | head -n 1 | cut -d'"' -f2 | cut -d'.' -f1)
echo "✓ Java found: $(java -version 2>&1 | head -n 1)"

if [ "$JAVA_VERSION" -lt 11 ]; then
    echo "⚠️  Warning: Java $JAVA_VERSION detected. Android SDK requires Java 11 or later."
    echo "   Consider upgrading to Java 17 for best compatibility."
fi

# Detect if running on ARM64 and warn about emulation if needed
ARCH=$(uname -m)
if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
    echo "✓ Running on ARM64 architecture"
    if [[ "$OSTYPE" != "darwin"* ]]; then
        echo "⚠️  Note: Android SDK tools may run via x86_64 emulation on ARM64 Linux"
        echo "   Ensure you have binfmt or similar for x86_64 binary support"
    fi
fi

# 1. Setup Android SDK and NDK
# --------------------------------------------------
echo "--- 1. Setting up Android SDK and NDK ---"
mkdir -p "$ANDROID_SDK"

if [ ! -d "$ANDROID_SDK/cmdline-tools/latest" ]; then
    echo "1.1 Downloading Android Command Line Tools..."
    echo "Using: $TOOLS_ZIP"
    download_and_extract "https://dl.google.com/android/repository/$TOOLS_ZIP" \
        "cmdline-tools.zip" \
        "$ANDROID_SDK"
    
    # The cmdline-tools comes in a subdirectory called "cmdline-tools"
    # We need to move it to cmdline-tools/latest
    mkdir -p "$ANDROID_SDK/cmdline-tools/latest"
    if [ -d "$ANDROID_SDK/cmdline-tools/bin" ]; then
        # Files are directly in cmdline-tools/
        mv "$ANDROID_SDK/cmdline-tools"/* "$ANDROID_SDK/cmdline-tools/latest/" 2>/dev/null || true
    elif [ -d "$ANDROID_SDK/cmdline-tools/cmdline-tools" ]; then
        # Files are in cmdline-tools/cmdline-tools/
        mv "$ANDROID_SDK/cmdline-tools/cmdline-tools"/* "$ANDROID_SDK/cmdline-tools/latest/"
        rmdir "$ANDROID_SDK/cmdline-tools/cmdline-tools"
    fi
fi

SDK_MANAGER="$ANDROID_SDK/cmdline-tools/latest/bin/sdkmanager"

if [ ! -f "$SDK_MANAGER" ]; then
    echo "Error: sdkmanager not found at $SDK_MANAGER"
    echo "Please verify the cmdline-tools installation."
    exit 1
fi

# Install required packages
echo "1.2 Installing required SDK packages (platform-tools, build-tools, NDK, platform-$SDK_VERSION)..."
yes | "$SDK_MANAGER" --sdk_root="$ANDROID_SDK" --licenses 2>/dev/null || true
"$SDK_MANAGER" --sdk_root="$ANDROID_SDK" \
    "platform-tools" \
    "build-tools;$BUILD_TOOLS_VERSION" \
    "platforms;android-$SDK_VERSION" \
    "ndk;$NDK_VERSION"

if [ ! -d "$ANDROID_NDK" ]; then
    echo "Error: NDK directory not found after install. Check NDK_VERSION."
    echo "Looking for: $ANDROID_NDK"
    echo "Available NDK versions:"
    ls -la "$ANDROID_SDK/ndk/" 2>/dev/null || echo "No NDK directory found"
    exit 1
fi

echo "--- Android Setup Complete ---"

# 2. Download FPC Source (if needed)
# --------------------------------------------------
echo "--- 2. Setting up FPC Source Code ---"

if [ ! -d "$FPC_SRC" ]; then
    echo "FPC source not found. Downloading to: $FPC_SRC_LOCAL"
    
    # Detect FPC version
    FPC_VERSION=$(fpc -iV 2>/dev/null || echo "3.2.2")
    echo "Detected FPC version: $FPC_VERSION"
    
    mkdir -p "$ANDROID_ROOT"
    
    # For FPC 3.3.1 (development version), use main branch
    # For stable versions (3.2.x), use the release branch
    if [[ "$FPC_VERSION" == "3.3."* ]]; then
        echo "Development version detected, using main branch..."
        FPC_SRC_URL="https://gitlab.com/freepascal.org/fpc/source/-/archive/main/source-main.tar.gz"
        EXTRACTED_NAME="source-main"
    else
        echo "Stable version detected, using release branch..."
        FPC_VERSION_UNDERSCORE="${FPC_VERSION//./_}"
        FPC_SRC_URL="https://gitlab.com/freepascal.org/fpc/source/-/archive/release_${FPC_VERSION_UNDERSCORE}/source-release_${FPC_VERSION_UNDERSCORE}.tar.gz"
        EXTRACTED_NAME="source-release_${FPC_VERSION_UNDERSCORE}"
    fi
    
    echo "Downloading FPC source from GitLab..."
    echo "URL: $FPC_SRC_URL"
    
    if command -v curl >/dev/null 2>&1; then
        curl -L -f -o "$ANDROID_ROOT/fpcsrc.tar.gz" "$FPC_SRC_URL"
        DOWNLOAD_STATUS=$?
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$ANDROID_ROOT/fpcsrc.tar.gz" "$FPC_SRC_URL"
        DOWNLOAD_STATUS=$?
    else
        echo "Error: Neither curl nor wget found."
        exit 1
    fi
    
    if [ $DOWNLOAD_STATUS -ne 0 ]; then
        echo "Error: Download failed."
        echo "You can manually download FPC source from:"
        echo "  https://www.freepascal.org/down/source/sources.html"
        echo "Extract it to: $FPC_SRC_LOCAL"
        exit 1
    fi
    
    # Verify it's a valid tar.gz file
    if ! file "$ANDROID_ROOT/fpcsrc.tar.gz" | grep -q "gzip compressed"; then
        echo "Error: Downloaded file is not a valid tar.gz archive."
        echo "This might be an HTML error page. Contents:"
        head -20 "$ANDROID_ROOT/fpcsrc.tar.gz"
        rm "$ANDROID_ROOT/fpcsrc.tar.gz"
        echo ""
        echo "Please manually download FPC source from:"
        echo "  https://www.freepascal.org/down/source/sources.html"
        echo "Extract it to: $FPC_SRC_LOCAL"
        exit 1
    fi
    
    echo "Extracting FPC source..."
    tar -xzf "$ANDROID_ROOT/fpcsrc.tar.gz" -C "$ANDROID_ROOT"
    
    # Find the extracted directory
    EXTRACTED_DIR="$ANDROID_ROOT/$EXTRACTED_NAME"
    
    if [ ! -d "$EXTRACTED_DIR" ]; then
        echo "Error: Could not find extracted FPC source directory: $EXTRACTED_DIR"
        echo "Listing contents of $ANDROID_ROOT:"
        ls -la "$ANDROID_ROOT"
        exit 1
    fi
    
    mv "$EXTRACTED_DIR" "$FPC_SRC_LOCAL"
    rm "$ANDROID_ROOT/fpcsrc.tar.gz"
    
    FPC_SRC="$FPC_SRC_LOCAL"
    echo "✓ FPC source downloaded to: $FPC_SRC"
else
    echo "✓ FPC source found at: $FPC_SRC"
fi

# 3. Build FPC Android Cross-Compiler (if needed)
# --------------------------------------------------
# Detect FPC installation location and version
FPC_VERSION_FULL=$(fpc -iV 2>/dev/null || echo "3.2.2")
FPC_LIB_BASE=$(fpc -iSP 2>/dev/null || echo "/usr/local/lib/fpc")

# Build in local directory to avoid permission issues
FPC_INSTALL_PREFIX="$ANDROID_ROOT/fpc-cross"
mkdir -p "$FPC_INSTALL_PREFIX"

FPC_CROSS_COMPILER="$FPC_INSTALL_PREFIX/ppc${FPC_TARGET_CPU}"

if [ ! -f "$FPC_CROSS_COMPILER" ]; then
    echo "--- 3. Building FPC Android Cross-Compiler ---"
    echo "Installation prefix: $FPC_INSTALL_PREFIX"
    echo "FPC version: $FPC_VERSION_FULL"
    
    if [ ! -d "$FPC_SRC" ]; then
        echo "Error: FPC source directory $FPC_SRC not found even after download attempt."
        echo "Please manually install FPC source or check the download."
        exit 1
    fi
    
    cd "$FPC_SRC"
    
    echo "This may take a few minutes..."
    echo "Building as regular user in: $FPC_INSTALL_PREFIX"
    
    # Set up Android sysroot for linking
    ANDROID_SYSROOT="${ANDROID_NDK}/toolchains/llvm/prebuilt/${NDK_PREBUILT_DIR}/sysroot"
    ANDROID_LIB_PATH="${ANDROID_SYSROOT}/usr/lib/${FPC_TARGET_CPU}-linux-android/${SDK_VERSION}"
    
    # Build cross-compiler for Android ARM64 as regular user
    make crossinstall \
        OS_TARGET="${FPC_TARGET_OS}" \
        CPU_TARGET="${FPC_TARGET_CPU}" \
        CROSSBINDIR="${NDK_BIN}" \
        BINUTILSPREFIX="${FPC_TARGET_CPU}-linux-android-" \
        INSTALL_PREFIX="$FPC_INSTALL_PREFIX" \
        OPT="-Fl${ANDROID_LIB_PATH} -XR${ANDROID_SYSROOT}"
    
    BUILD_STATUS=$?
    
    if [ $BUILD_STATUS -ne 0 ]; then
        echo ""
        echo "Error: Cross-compiler build failed!"
        echo ""
        echo "This is a common issue when building FPC cross-compilers for Android."
        echo "Instead of building the cross-compiler, you can use the native FPC compiler"
        echo "with proper cross-compilation flags."
        echo ""
        echo "The script will continue and attempt to compile your project directly."
        echo ""
        # Don't exit, continue with compilation attempt
    else
        echo "--- FPC Cross-Compiler Built ---"
    fi

    cd - # Return to original directory
else
    echo "--- 3. FPC Cross-Compiler found at $FPC_CROSS_COMPILER ---"
fi

# Add cross-compiler to PATH if it exists
if [ -f "$FPC_CROSS_COMPILER" ]; then
    export PATH="$FPC_INSTALL_PREFIX:$PATH"
fi

# 4. Compile Free Pascal Code to Shared Library
# --------------------------------------------------
echo "--- 4. Compiling Free Pascal Code to Shared Library (.so) ---"
mkdir -p "${BUILD_DIR}/libs/${FPC_TARGET_CPU}"

# Define the library name that Android will look for
SHARED_LIB_NAME="lib$(echo "$APP_NAME" | tr '[:upper:]' '[:lower:]').so"
SHARED_LIB_PATH="${BUILD_DIR}/libs/${FPC_TARGET_CPU}/${SHARED_LIB_NAME}"

# Set up Android sysroot and library paths
ANDROID_SYSROOT="${ANDROID_NDK}/toolchains/llvm/prebuilt/${NDK_PREBUILT_DIR}/sysroot"
ANDROID_LIB_PATH="${ANDROID_SYSROOT}/usr/lib/${FPC_TARGET_CPU}-linux-android/${SDK_VERSION}"

# Use the clang wrapper from NDK for better compatibility
CLANG_TARGET="${FPC_TARGET_CPU}-linux-android${SDK_VERSION}"
export CC="${NDK_BIN}/${CLANG_TARGET}-clang"
export LD="${NDK_BIN}/ld.lld"

echo "Using Android NDK toolchain:"
echo "  Sysroot: $ANDROID_SYSROOT"
echo "  Lib path: $ANDROID_LIB_PATH"
echo "  Compiler: $CC"

# FPC Flags for Android cross-compilation
# -Paarch64: Target ARM64 processor (use aarch64, not arm64)
# -Tandroid: Target Android OS
# -CfVFPV3: Use VFPv3 floating point
# -XR: Set sysroot
# -Fl: Add library search path
# -FD: Set cross-binutils directory
fpc -Paarch64 -Tandroid \
    -CfVFPV3 \
    -XR"${ANDROID_SYSROOT}" \
    -Fl"${ANDROID_LIB_PATH}" \
    -Fl"${SDL_LIB_DIR}" \
    -FD"${NDK_BIN}" \
    -O2 -WD -Xs -Fu. \
    -k-L"${ANDROID_LIB_PATH}" \
    -k-lSDL2 -k-lSDL2_image -k-lSDL2_ttf \
    -Xc -o"${SHARED_LIB_PATH}" \
    "${FPC_PROJECT}"

if [ $? -ne 0 ]; then
    echo ""
    echo "FPC Compilation failed!"
    echo ""
    echo "Common issues:"
    echo "1. Missing SDL2 libraries in: ${SDL_LIB_DIR}"
    echo "2. Incompatible FPC version (need 3.2.2+ for Android)"
    echo "3. Missing Android NDK tools"
    echo ""
    exit 1
fi

echo "Shared library created: ${SHARED_LIB_PATH}"

# 5. Generate Android Packaging Files
# --------------------------------------------------
echo "--- 5. Generating Minimal Android Packaging Files ---"

mkdir -p "${BUILD_DIR}/src"
mkdir -p "${BUILD_DIR}/res/values"
mkdir -p "${BUILD_DIR}/assets"
rm -rf "${BUILD_DIR}/classes"

# 4.1. Android Manifest
cat > "${BUILD_DIR}/AndroidManifest.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="${BUNDLE_ID}"
    android:versionCode="1"
    android:versionName="1.0">

    <uses-sdk android:minSdkVersion="21" android:targetSdkVersion="${SDK_VERSION}" />
    <uses-feature android:glEsVersion="0x00020000" android:required="true" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28" />

    <application
        android:label="@string/app_name"
        android:icon="@drawable/ic_launcher"
        android:theme="@android:style/Theme.NoTitleBar.Fullscreen"
        android:allowBackup="true">
        <activity android:name="org.libsdl.app.SDLActivity"
                  android:label="@string/app_name"
                  android:configChanges="keyboard|keyboardHidden|orientation|screenSize"
                  android:launchMode="singleTask">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF

# 4.2. String Resources
cat > "${BUILD_DIR}/res/values/strings.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">${APP_NAME}</string>
</resources>
EOF

# 4.3. Copy Game Assets
if [ -d "${ASSETS_DIR}" ]; then
    cp -R "${ASSETS_DIR}" "${BUILD_DIR}/assets/"
    echo "Assets copied to ${BUILD_DIR}/assets/"
else
    echo "Warning: Assets directory ${ASSETS_DIR} not found"
fi

# 6. Package and Sign APK
# --------------------------------------------------
echo "--- 6. Packaging and Signing APK ---"

UNSIGNED_APK="${BUILD_DIR}/temp.unsigned.apk"
ALIGNED_APK="${BUILD_DIR}/temp.aligned.apk"
FINAL_APK="${BUILD_DIR}/${OUTPUT_APK_NAME}"

# 5.1. Generate Debug Keystore if it doesn't exist
if [ ! -f "$KEYSTORE_PATH" ]; then
    echo "Generating debug keystore..."
    keytool -genkey -v -keystore "$KEYSTORE_PATH" \
        -alias "$KEY_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
        -storepass "$STORE_PASS" -keypass "$KEY_PASS" \
        -dname "CN=Android Debug,O=Android,C=US"
fi

# 5.2. Package (using aapt from build-tools)
echo "Packaging resources and native libraries..."
aapt package -f -M "${BUILD_DIR}/AndroidManifest.xml" \
    -A "${BUILD_DIR}/assets" \
    -S "${BUILD_DIR}/res" \
    -I "$ANDROID_SDK/platforms/android-${SDK_VERSION}/android.jar" \
    -F "${UNSIGNED_APK}" \
    --auto-add-overlay

# Add Native Library
cd "${BUILD_DIR}"
zip -r "temp.unsigned.apk" "libs"
cd -

# 5.3. Signing the APK
echo "Signing APK..."
apksigner sign --ks "$KEYSTORE_PATH" \
    --ks-key-alias "$KEY_ALIAS" \
    --ks-pass "pass:$STORE_PASS" \
    --key-pass "pass:$KEY_PASS" \
    --out "${ALIGNED_APK}" \
    "${UNSIGNED_APK}"

# 5.4. Aligning the APK
echo "Aligning APK..."
zipalign -f 4 "${ALIGNED_APK}" "${FINAL_APK}"
rm "${UNSIGNED_APK}" "${ALIGNED_APK}"

echo "=================================================="
echo "✅ BUILD SUCCESSFUL"
echo "Final APK: ${FINAL_APK}"
echo "=================================================="

# 7. VS Code Generator
# --------------------------------------------------
echo "--- 7. Generating VS Code Configuration ---"
VSCODE_DIR=".vscode"
mkdir -p "$VSCODE_DIR"

# Generate tasks.json
cat > "${VSCODE_DIR}/tasks.json" <<EOF
{
    "version": "2.0.0",
    "tasks": [
        {
            "label": "Build Android APK",
            "type": "shell",
            "command": "./build_android.sh",
            "group": {
                "kind": "build",
                "isDefault": true
            },
            "presentation": {
                "reveal": "always",
                "panel": "new"
            },
            "problemMatcher": []
        },
        {
            "label": "Install and Run on Device (ADB)",
            "type": "shell",
            "command": "${ANDROID_SDK}/platform-tools/adb install -r ${BUILD_DIR}/${OUTPUT_APK_NAME} && ${ANDROID_SDK}/platform-tools/adb logcat -c && ${ANDROID_SDK}/platform-tools/adb shell am start -n ${BUNDLE_ID}/org.libsdl.app.SDLActivity",
            "group": "test",
            "presentation": {
                "reveal": "always",
                "panel": "new"
            },
            "problemMatcher": []
        }
    ]
}
EOF

# Generate launch.json
cat > "${VSCODE_DIR}/launch.json" <<EOF
{
    "version": "0.2.0",
    "configurations": [
        {
            "name": "Build & Launch Android",
            "request": "launch",
            "type": "node",
            "preLaunchTask": "Build Android APK",
            "runtimeExecutable": "${ANDROID_SDK}/platform-tools/adb",
            "runtimeArgs": [
                "shell",
                "am",
                "start",
                "-n",
                "${BUNDLE_ID}/org.libsdl.app.SDLActivity"
            ],
            "console": "integratedTerminal",
            "outputCapture": "stdOut"
        }
    ]
}
EOF

echo "--- VS Code configuration files created in .vscode/ ---"

echo ""
echo "--- Next Steps ---"
echo "1. Compile SDL2 static libraries for aarch64 and place in: ${SDL_LIB_DIR}/"
echo "2. Run: ./build_android.sh"
echo "3. To install: ${ANDROID_SDK}/platform-tools/adb install -r ${FINAL_APK}"
