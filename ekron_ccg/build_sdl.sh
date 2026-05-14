#!/bin/bash

# SDL2 Multi-Platform Build Script
# Builds for macOS, Windows, Linux, iOS, and Android

set -e

echo "========================================"
echo "SDL2 Card Game Build Script"
echo "========================================"
echo ""

# Configuration
PROJECT_DIR="/Users/pedro/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg_sdl"
APP_NAME="CardGame"
BUILD_DIR="$PROJECT_DIR/builds-sdl"

cd "$PROJECT_DIR"

# Check for FPC
# ==========================================================
# FPC FIX: ensure compiler and RTL come from same toolchain
# ==========================================================

# 1) Detect fpcupdeluxe FPC
if [ -x "$HOME/fpcupdeluxe/fpc/bin/fpc" ]; then
    echo "Using fpcupdeluxe FPC toolchain"
    export PATH="$HOME/fpcupdeluxe/fpc/bin:$PATH"

    # Auto-detect matching FPCDIR
    FPC_VERSION_DETECTED=$(fpc -iV)
    export FPCDIR="$HOME/fpcupdeluxe/fpc/lib/fpc/$FPC_VERSION_DETECTED"

    if [ ! -d "$FPCDIR" ]; then
        echo "WARNING: FPCDIR not found: $FPCDIR"
        echo "Falling back to autodetection..."
        export FPCDIR=$(dirname "$(dirname "$(command -v fpc)")")/lib/fpc/$FPC_VERSION_DETECTED
    fi

# 2) Else, use Homebrew/system FPC
else
    echo "Using system-installed FPC"

    FPC_VERSION_DETECTED=$(fpc -iV)
    export FPCDIR="/usr/local/lib/fpc/$FPC_VERSION_DETECTED"

    # OR for Homebrew ARM:
    if [ ! -d "$FPCDIR" ]; then
        export FPCDIR="/opt/homebrew/Cellar/fpc/$FPC_VERSION_DETECTED/lib/fpc/$FPC_VERSION_DETECTED"
    fi
fi

echo "FPCDIR set to: $FPCDIR"
echo ""
# ==========================================================

echo "FPC Version: $(fpc -iV)"
echo ""

# Check for SDL2
echo "Checking SDL2 dependencies..."
SDL2_FOUND=false

if pkg-config --exists sdl2; then
    SDL2_FOUND=true
    echo "✓ SDL2 found: $(pkg-config --modversion sdl2)"
else
    echo "❌ SDL2 not found"
    echo ""
    echo "Install SDL2 with:"
    echo "  brew install sdl2 sdl2_image sdl2_ttf"
    exit 1
fi

if pkg-config --exists SDL2_image; then
    echo "✓ SDL2_image found"
else
    echo "⚠️  SDL2_image not found (optional)"
fi

if pkg-config --exists SDL2_ttf; then
    echo "✓ SDL2_ttf found"
else
    echo "⚠️  SDL2_ttf not found (recommended for text)"
fi

echo ""

# Select target platform
echo "Select build target:"
echo "1) macOS (native)"
echo "2) Windows x86_64"
echo "3) Linux x86_64"
echo "4) iOS (ARM64)"
echo "5) All desktop platforms"
read -p "Choice [1-5]: " PLATFORM_CHOICE

case $PLATFORM_CHOICE in
    1) BUILD_MACOS=true; BUILD_WINDOWS=false; BUILD_LINUX=false; BUILD_IOS=false ;;
    2) BUILD_MACOS=false; BUILD_WINDOWS=true; BUILD_LINUX=false; BUILD_IOS=false ;;
    3) BUILD_MACOS=false; BUILD_WINDOWS=false; BUILD_LINUX=true; BUILD_IOS=false ;;
    4) BUILD_MACOS=false; BUILD_WINDOWS=false; BUILD_LINUX=false; BUILD_IOS=true ;;
    5) BUILD_MACOS=true; BUILD_WINDOWS=true; BUILD_LINUX=true; BUILD_IOS=false ;;
    *) echo "Invalid choice"; exit 1 ;;
esac

# Clean previous builds
echo ""
echo "Cleaning previous builds..."
mkdir -p "$BUILD_DIR"
rm -rf "$BUILD_DIR"/*

# ============================================
# BUILD FOR MACOS
# ============================================
if [ "$BUILD_MACOS" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for macOS"
    echo "========================================"
    
    mkdir -p "$BUILD_DIR/macos"
    mkdir -p "lib/aarch64-darwin-sdl"
    
    echo "Compiling macOS SDL2 application..."
    
    SDL2_CFLAGS=$(pkg-config --cflags sdl2 SDL2_image SDL2_ttf)
    SDL2_LIBS=$(pkg-config --libs sdl2 SDL2_image SDL2_ttf)
    
    fpc \
        -Tdarwin \
        -Paarch64 \
        -MObjFPC \
        -Scghi \
        -O2 \
        -gl \
        -k"$SDL2_LIBS" \
        -Fu"$PROJECT_DIR" \
        -FU"$PROJECT_DIR/lib/aarch64-darwin-sdl/" \
        -FE"$BUILD_DIR/macos/" \
        -o"$BUILD_DIR/macos/$PROJECT_NAME" \
        "$PROJECT_NAME.lpr"
    
    if [ $? -eq 0 ]; then
        echo "✓ Compilation successful for macOS"
        
        # Create .app bundle
        APP_BUNDLE="$BUILD_DIR/macos/${APP_NAME}.app"
        mkdir -p "$APP_BUNDLE/Contents/MacOS"
        mkdir -p "$APP_BUNDLE/Contents/Resources"
        mkdir -p "$APP_BUNDLE/Contents/Frameworks"
        
        # Copy executable
        cp "$BUILD_DIR/macos/$PROJECT_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
        chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
        
        # Copy assets
        if [ -d "assets" ]; then
            cp -r assets "$APP_BUNDLE/Contents/Resources/"
        fi
        
        # Copy SDL2 frameworks (if using Homebrew)
        if [ -d "/opt/homebrew/lib" ]; then
            echo "Copying SDL2 frameworks..."
            cp -r /opt/homebrew/lib/libSDL2*.dylib "$APP_BUNDLE/Contents/Frameworks/" 2>/dev/null || true
        fi
        
        # Create Info.plist
        cat > "$APP_BUNDLE/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.ekron.$APP_NAME</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF
        
        echo "✓ macOS build complete: $APP_BUNDLE"
        file "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
    else
        echo "✗ Compilation failed for macOS"
    fi
fi

# ============================================
# BUILD FOR WINDOWS
# ============================================
if [ "$BUILD_WINDOWS" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Windows x86_64"
    echo "========================================"
    
    mkdir -p "$BUILD_DIR/windows"
    mkdir -p "lib/x86_64-win64-sdl"
    
    echo "Note: Windows SDL2 build requires SDL2 development libraries"
    echo "Download from: https://www.libsdl.org/download-2.0.php"
    echo ""
    echo "Compiling Windows SDL2 application..."
    
    fpc \
        -Twin64 \
        -Px86_64 \
        -MObjFPC \
        -Scghi \
        -O2 \
        -WG \
        -Fu"$PROJECT_DIR" \
        -FU"$PROJECT_DIR/lib/x86_64-win64-sdl/" \
        -FE"$BUILD_DIR/windows/" \
        -o"$BUILD_DIR/windows/${APP_NAME}.exe" \
        "$PROJECT_NAME.lpr"
    
    if [ $? -eq 0 ]; then
        echo "✓ Compilation successful for Windows"
        echo ""
        echo "Remember to include SDL2.dll, SDL2_image.dll, and SDL2_ttf.dll"
        echo "with your Windows distribution!"
    else
        echo "✗ Compilation failed for Windows"
    fi
fi

# ============================================
# BUILD FOR LINUX
# ============================================
if [ "$BUILD_LINUX" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Linux x86_64"
    echo "========================================"
    
    mkdir -p "$BUILD_DIR/linux"
    mkdir -p "lib/x86_64-linux-sdl"
    
    echo "Compiling Linux SDL2 application..."
    
    fpc \
        -Tlinux \
        -Px86_64 \
        -MObjFPC \
        -Scghi \
        -O2 \
        -Fu"$PROJECT_DIR" \
        -FU"$PROJECT_DIR/lib/x86_64-linux-sdl/" \
        -FE"$BUILD_DIR/linux/" \
        -o"$BUILD_DIR/linux/$PROJECT_NAME" \
        "$PROJECT_NAME.lpr"
    
    if [ $? -eq 0 ]; then
        echo "✓ Compilation successful for Linux"
        chmod +x "$BUILD_DIR/linux/$PROJECT_NAME"
    else
        echo "✗ Compilation failed for Linux"
    fi
fi

# ============================================
# BUILD FOR IOS
# ============================================
if [ "$BUILD_IOS" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for iOS"
    echo "========================================"
    
    echo "iOS build requires:"
    echo "  1. SDL2 iOS framework"
    echo "  2. Xcode with iOS SDK"
    echo "  3. FPC iOS cross-compiler"
    echo ""
    echo "This is an advanced build target."
    echo "Please refer to SDL2 iOS documentation."
fi

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""
echo "Output directory: $BUILD_DIR"
echo ""

if [ "$BUILD_MACOS" = true ] && [ -d "$BUILD_DIR/macos/${APP_NAME}.app" ]; then
    echo "macOS:"
    echo "  App: $BUILD_DIR/macos/${APP_NAME}.app"
    echo "  Run: open $BUILD_DIR/macos/${APP_NAME}.app"
    echo ""
fi

if [ "$BUILD_WINDOWS" = true ] && [ -f "$BUILD_DIR/windows/${APP_NAME}.exe" ]; then
    echo "Windows:"
    echo "  Executable: $BUILD_DIR/windows/${APP_NAME}.exe"
    echo "  Remember to include SDL2 DLLs!"
    echo ""
fi

if [ "$BUILD_LINUX" = true ] && [ -f "$BUILD_DIR/linux/$PROJECT_NAME" ]; then
    echo "Linux:"
    echo "  Executable: $BUILD_DIR/linux/$PROJECT_NAME"
    echo ""
fi

echo "SDL2 build system ready!"
echo ""
