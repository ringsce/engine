#!/bin/bash

# Multi-Platform Build Script
# Builds for macOS, Windows (x86_64 + ARM64) and Linux (ARM64) using lazbuild / fpc

set -e

echo "========================================"
echo "Multi-Platform Build Script (Lazarus)"
echo "========================================"
echo ""

# Configuration
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/projects"
PROJECT_NAME="ccg"
SDL_PROJECT_NAME="ccg_sdl_standalone"
SDL3_PROJECT_NAME="ccg_sdl3_standalone"
APP_NAME="CardGame"
BUILD_DIR="$PROJECT_DIR/builds"

# Cross-compilation toolchain (used for the SDL2/SDL3-based aarch64 targets)
FPC_BINDIR="/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin"
PPCA64="$FPC_BINDIR/ppca64"
SDL2_UNITS="$PROJECT_DIR/../tools/SDL2-for-Pascal/units"
SDL3_UNITS="$PROJECT_DIR/../tools/SDL3-for-Pascal/units"
CROSS_LIB="/Users/pedro/fpcupdeluxe/cross/lib"
LINUX_GCC_PREFIX="aarch64-unknown-linux-gnu"
LINUX_SYSROOT_LIB="$(brew --prefix $LINUX_GCC_PREFIX)/toolchain/$LINUX_GCC_PREFIX/sysroot/usr/lib"
LINUX_GCC_LIBDIR="$(dirname "$(find -L "$(brew --prefix $LINUX_GCC_PREFIX)/toolchain/lib/gcc/$LINUX_GCC_PREFIX" -name crtbegin.o | head -1)")"

# Native macOS toolchain (used for the macOS SDL3 standalone build)
MACOS_FPC_UNITS="/Users/pedro/fpcupdeluxe/fpc/units/aarch64-darwin"
MACOS_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

cd "$PROJECT_DIR"

# Check for lazbuild
if ! command -v lazbuild &> /dev/null; then
    echo "Error: lazbuild not found"
    echo ""
    echo "Please ensure Lazarus is installed and lazbuild is in your PATH."
    echo "Typical locations:"
    echo "  - /Applications/Lazarus.app/Contents/MacOS/lazbuild"
    echo "  - ~/fpcupdeluxe/lazarus/lazbuild"
    echo ""
    echo "You can add it to PATH with:"
    echo "  export PATH=\"/Applications/Lazarus.app/Contents/MacOS:\$PATH\""
    exit 1
fi

echo "Using lazbuild: $(which lazbuild)"
echo "Lazarus version: $(lazbuild --version | head -1)"
echo ""

# Select target platform
echo "Select build target:"
echo "1) macOS (native)"
echo "2) Windows x86_64"
echo "3) Linux ARM64 (SDL2)"
echo "4) Windows ARM64 (SDL2)"
echo "5) macOS (SDL3 standalone)"
echo "6) Linux ARM64 (SDL3)"
echo "7) Windows ARM64 (SDL3)"
echo "8) All platforms"
read -p "Choice [1-8]: " PLATFORM_CHOICE

BUILD_MACOS=false; BUILD_WIN_X64=false; BUILD_LINUX_ARM64=false; BUILD_WIN_ARM64=false
BUILD_MACOS_SDL3=false; BUILD_LINUX_ARM64_SDL3=false; BUILD_WIN_ARM64_SDL3=false

case $PLATFORM_CHOICE in
    1) BUILD_MACOS=true ;;
    2) BUILD_WIN_X64=true ;;
    3) BUILD_LINUX_ARM64=true ;;
    4) BUILD_WIN_ARM64=true ;;
    5) BUILD_MACOS_SDL3=true ;;
    6) BUILD_LINUX_ARM64_SDL3=true ;;
    7) BUILD_WIN_ARM64_SDL3=true ;;
    8) BUILD_MACOS=true;  BUILD_WIN_X64=true;  BUILD_LINUX_ARM64=true;  BUILD_WIN_ARM64=true
       BUILD_MACOS_SDL3=true; BUILD_LINUX_ARM64_SDL3=true; BUILD_WIN_ARM64_SDL3=true ;;
    *) echo "Invalid choice"; exit 1 ;;
esac

# Clean previous builds (preserve the folder itself)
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

    # Create output directories
    mkdir -p "$BUILD_DIR/macos"

    echo "Compiling macOS application with lazbuild..."

    set +e
    lazbuild \
        --cpu=aarch64 \
        --os=darwin \
        --widgetset=cocoa \
        --build-all \
        "$PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ]; then
        echo "✓ Compilation successful for macOS"

        # Find the compiled executable
        if [ -f "$PROJECT_NAME" ]; then
            COMPILED_EXE="$PROJECT_NAME"
        elif [ -f "lib/aarch64-darwin/$PROJECT_NAME" ]; then
            COMPILED_EXE="lib/aarch64-darwin/$PROJECT_NAME"
        else
            echo "❌ Could not find compiled executable"
            exit 1
        fi

        # Create .app bundle structure
        APP_BUNDLE="$BUILD_DIR/macos/${APP_NAME}.app"
        echo "Creating .app bundle: $APP_BUNDLE"

        mkdir -p "$APP_BUNDLE/Contents/MacOS"
        mkdir -p "$APP_BUNDLE/Contents/Resources"

        # Copy executable to bundle
        cp "$COMPILED_EXE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
        chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

        # Copy assets to bundle
        if [ -d "assets" ]; then
            echo "Copying assets to bundle..."
            cp -r assets "$APP_BUNDLE/Contents/Resources/"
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
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleSignature</key>
    <string>????</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

        # Create DMG (optional)
        echo "Creating DMG installer..."
        DMG_NAME="${APP_NAME}-macOS.dmg"

        # Remove old DMG if exists
        rm -f "$BUILD_DIR/macos/$DMG_NAME"

        # Create temporary DMG folder
        DMG_TEMP="$BUILD_DIR/macos/dmg_temp"
        mkdir -p "$DMG_TEMP"
        cp -r "$APP_BUNDLE" "$DMG_TEMP/"

        # Create symbolic link to Applications
        ln -s /Applications "$DMG_TEMP/Applications"

        # Create DMG
        hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_TEMP" -ov -format UDZO "$BUILD_DIR/macos/$DMG_NAME"

        # Clean up temp
        rm -rf "$DMG_TEMP"

        echo "✓ macOS build complete!"
        echo "  App Bundle: $APP_BUNDLE"
        echo "  DMG: $BUILD_DIR/macos/$DMG_NAME"

        # Show file info
        file "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
        echo ""
    else
        echo "✗ Compilation failed for macOS"
        exit 1
    fi
fi

# ============================================
# BUILD FOR WINDOWS x86_64 (LCL/win32)
# ============================================
if [ "$BUILD_WIN_X64" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Windows x86_64"
    echo "========================================"

    mkdir -p "$BUILD_DIR/windows-x86_64"

    echo "Compiling for Windows x86_64 with lazbuild..."

    set +e
    lazbuild \
        --cpu=x86_64 \
        --os=win64 \
        --widgetset=win32 \
        --build-all \
        "$PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ]; then
        echo "✓ Compilation successful for x86_64"

        if [ -f "${PROJECT_NAME}.exe" ]; then
            COMPILED_EXE="${PROJECT_NAME}.exe"
        elif [ -f "lib/x86_64-win64/${PROJECT_NAME}.exe" ]; then
            COMPILED_EXE="lib/x86_64-win64/${PROJECT_NAME}.exe"
        else
            echo "❌ Could not find compiled .exe file"
            exit 1
        fi

        cp "$COMPILED_EXE" "$BUILD_DIR/windows-x86_64/${APP_NAME}.exe"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/windows-x86_64/"
        fi

        mkdir -p "$BUILD_DIR/windows-x86_64/installer"

        cat > "$BUILD_DIR/windows-x86_64/README.txt" << EOF
$APP_NAME for Windows

Version: 1.0
Architecture: x86_64

Installation:
1. Extract all files to a folder
2. Run $APP_NAME.exe
3. (Optional) Create a desktop shortcut

Requirements:
- Windows 10 version 1809 or later

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        cat > "$BUILD_DIR/windows-x86_64/Launch.bat" << EOF
@echo off
cd /d "%~dp0"
start "" "%~dp0${APP_NAME}.exe"
EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && zip -r "${APP_NAME}-Windows-x86_64.zip" "windows-x86_64/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Windows-x86_64.zip"
    else
        echo "✗ Compilation failed for x86_64"
    fi
fi

# ============================================
# BUILD FOR LINUX ARM64 (SDL2 standalone)
# ============================================
if [ "$BUILD_LINUX_ARM64" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Linux ARM64 (SDL2)"
    echo "========================================"

    mkdir -p "$BUILD_DIR/linux-aarch64"
    OUT_DIR="lib/aarch64-linux-sdl"
    mkdir -p "$OUT_DIR"

    echo "Compiling for Linux ARM64 with fpc..."

    set +e
    PPC_CONFIG_PATH="$FPC_BINDIR" "$PPCA64" \
        -Paarch64 -Tlinux -XP${LINUX_GCC_PREFIX}- \
        -Fu"$SDL2_UNITS" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux/fcl-base" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux/x11" \
        -Fl"$CROSS_LIB/aarch64-linux" \
        -Fl"$LINUX_SYSROOT_LIB" \
        -Fl"$LINUX_GCC_LIBDIR" \
        -k--allow-shlib-undefined \
        -k-rpath -k'$ORIGIN' \
        -FU"$OUT_DIR" \
        -o"$OUT_DIR/${SDL_PROJECT_NAME}" \
        "$SDL_PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ] && [ -f "$OUT_DIR/${SDL_PROJECT_NAME}" ]; then
        echo "✓ Compilation successful for Linux ARM64"

        cp "$OUT_DIR/${SDL_PROJECT_NAME}" "$BUILD_DIR/linux-aarch64/${APP_NAME}"
        chmod +x "$BUILD_DIR/linux-aarch64/${APP_NAME}"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/linux-aarch64/"
        fi

        # Bundle SDL2 shared libraries alongside the binary (loaded via -rpath '$ORIGIN')
        cp "$CROSS_LIB/aarch64-linux/libSDL2-2.0.so.0.3200.10" "$BUILD_DIR/linux-aarch64/"
        cp "$CROSS_LIB/aarch64-linux/libSDL2_ttf-2.0.so.0.2400.0" "$BUILD_DIR/linux-aarch64/"
        (cd "$BUILD_DIR/linux-aarch64" && \
            ln -sf libSDL2-2.0.so.0.3200.10 libSDL2-2.0.so.0 && \
            ln -sf libSDL2_ttf-2.0.so.0.2400.0 libSDL2_ttf-2.0.so.0)

        cat > "$BUILD_DIR/linux-aarch64/README.txt" << EOF
$APP_NAME for Linux ARM64

Version: 1.0
Architecture: aarch64

Installation:
1. Extract all files to a folder
2. Run ./$APP_NAME (make sure it is executable: chmod +x $APP_NAME)

Requirements:
- Linux aarch64 with X11 (libX11) and glibc
- Bundled libSDL2 / libSDL2_ttf are loaded from the same folder

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && tar -czf "${APP_NAME}-Linux-aarch64.tar.gz" "linux-aarch64/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Linux-aarch64.tar.gz"
        file "$BUILD_DIR/linux-aarch64/${APP_NAME}"
    else
        echo "✗ Compilation failed for Linux ARM64"
    fi
fi

# ============================================
# BUILD FOR WINDOWS ARM64 (SDL2 standalone)
# ============================================
if [ "$BUILD_WIN_ARM64" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Windows ARM64 (SDL2)"
    echo "========================================"

    mkdir -p "$BUILD_DIR/windows-aarch64"
    OUT_DIR="lib/aarch64-win64-sdl"
    mkdir -p "$OUT_DIR"

    echo "Compiling for Windows ARM64 with fpc..."

    set +e
    PPC_CONFIG_PATH="$FPC_BINDIR" "$PPCA64" \
        -Paarch64 -Twin64 -WG \
        -Fu"$SDL2_UNITS" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-win64/fcl-base" \
        -Fl"$CROSS_LIB/aarch64-win64" \
        -FU"$OUT_DIR" \
        -o"$OUT_DIR/${SDL_PROJECT_NAME}.exe" \
        "$SDL_PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ] && [ -f "$OUT_DIR/${SDL_PROJECT_NAME}.exe" ]; then
        echo "✓ Compilation successful for Windows ARM64"

        cp "$OUT_DIR/${SDL_PROJECT_NAME}.exe" "$BUILD_DIR/windows-aarch64/${APP_NAME}.exe"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/windows-aarch64/"
        fi

        # Bundle SDL2 DLLs alongside the executable
        cp "$CROSS_LIB/aarch64-win64/SDL2.dll" "$BUILD_DIR/windows-aarch64/"
        cp "$CROSS_LIB/aarch64-win64/SDL2_ttf.dll" "$BUILD_DIR/windows-aarch64/"

        mkdir -p "$BUILD_DIR/windows-aarch64/installer"

        cat > "$BUILD_DIR/windows-aarch64/README.txt" << EOF
$APP_NAME for Windows ARM64

Version: 1.0
Architecture: aarch64 (ARM64)

Installation:
1. Extract all files to a folder
2. Run $APP_NAME.exe
3. (Optional) Create a desktop shortcut

Requirements:
- Windows 11 on ARM (or Windows 10 ARM64)
- ARM64 processor (Surface Pro X, etc.)

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        cat > "$BUILD_DIR/windows-aarch64/Launch.bat" << EOF
@echo off
cd /d "%~dp0"
start "" "%~dp0${APP_NAME}.exe"
EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && zip -r "${APP_NAME}-Windows-aarch64.zip" "windows-aarch64/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Windows-aarch64.zip"
        file "$BUILD_DIR/windows-aarch64/${APP_NAME}.exe"
    else
        echo "✗ Compilation failed for Windows ARM64"
    fi
fi

# ============================================
# BUILD FOR MACOS (SDL3 standalone)
# ============================================
if [ "$BUILD_MACOS_SDL3" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for macOS (SDL3 standalone)"
    echo "========================================"

    mkdir -p "$BUILD_DIR/macos-sdl3"
    OUT_DIR="lib/sdl3-macos"
    mkdir -p "$OUT_DIR"

    echo "Compiling for macOS with fpc..."

    set +e
    "$FPC_BINDIR/fpc" \
        -n -dUSE_SDL3 \
        -Fu"$MACOS_FPC_UNITS/rtl" \
        -Fu"$MACOS_FPC_UNITS/*" \
        -Fu"$SDL3_UNITS" \
        -Fl"$(brew --prefix sdl3)/lib" \
        -Fl"$(brew --prefix sdl3_ttf)/lib" \
        -Fl"$MACOS_SDK/usr/lib" \
        -XR"$MACOS_SDK" \
        -FU"$OUT_DIR" \
        -o"$OUT_DIR/${SDL3_PROJECT_NAME}" \
        "$SDL3_PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ] && [ -f "$OUT_DIR/${SDL3_PROJECT_NAME}" ]; then
        echo "✓ Compilation successful for macOS (SDL3)"

        cp "$OUT_DIR/${SDL3_PROJECT_NAME}" "$BUILD_DIR/macos-sdl3/${APP_NAME}"
        chmod +x "$BUILD_DIR/macos-sdl3/${APP_NAME}"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/macos-sdl3/"
        fi

        cat > "$BUILD_DIR/macos-sdl3/README.txt" << EOF
$APP_NAME for macOS (SDL3 standalone)

Version: 1.0
Architecture: arm64

Installation:
1. Extract all files to a folder
2. Run ./$APP_NAME (make sure it is executable: chmod +x $APP_NAME)

Requirements:
- macOS 11.0 or later (Apple Silicon)
- SDL3 and SDL3_ttf installed via Homebrew (brew install sdl3 sdl3_ttf)

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && tar -czf "${APP_NAME}-macOS-SDL3.tar.gz" "macos-sdl3/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-macOS-SDL3.tar.gz"
        file "$BUILD_DIR/macos-sdl3/${APP_NAME}"
    else
        echo "✗ Compilation failed for macOS (SDL3)"
    fi
fi

# ============================================
# BUILD FOR LINUX ARM64 (SDL3 standalone)
# ============================================
if [ "$BUILD_LINUX_ARM64_SDL3" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Linux ARM64 (SDL3)"
    echo "========================================"

    mkdir -p "$BUILD_DIR/linux-aarch64-sdl3"
    OUT_DIR="lib/aarch64-linux-sdl3"
    mkdir -p "$OUT_DIR"

    echo "Compiling for Linux ARM64 with fpc..."

    set +e
    PPC_CONFIG_PATH="$FPC_BINDIR" "$PPCA64" \
        -Paarch64 -Tlinux -XP${LINUX_GCC_PREFIX}- -dUSE_SDL3 \
        -Fu"$SDL3_UNITS" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux/fcl-base" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux/x11" \
        -Fl"$CROSS_LIB/aarch64-linux" \
        -Fl"$LINUX_SYSROOT_LIB" \
        -Fl"$LINUX_GCC_LIBDIR" \
        -k--allow-shlib-undefined \
        -k-rpath -k'$ORIGIN' \
        -FU"$OUT_DIR" \
        -o"$OUT_DIR/${SDL3_PROJECT_NAME}" \
        "$SDL3_PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ] && [ -f "$OUT_DIR/${SDL3_PROJECT_NAME}" ]; then
        echo "✓ Compilation successful for Linux ARM64 (SDL3)"

        cp "$OUT_DIR/${SDL3_PROJECT_NAME}" "$BUILD_DIR/linux-aarch64-sdl3/${APP_NAME}"
        chmod +x "$BUILD_DIR/linux-aarch64-sdl3/${APP_NAME}"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/linux-aarch64-sdl3/"
        fi

        # Bundle SDL3 shared libraries alongside the binary (loaded via -rpath '$ORIGIN')
        cp "$CROSS_LIB/aarch64-linux/libSDL3.so.0.4.10" "$BUILD_DIR/linux-aarch64-sdl3/"
        cp "$CROSS_LIB/aarch64-linux/libSDL3_ttf.so.0.2.2" "$BUILD_DIR/linux-aarch64-sdl3/"
        (cd "$BUILD_DIR/linux-aarch64-sdl3" && \
            ln -sf libSDL3.so.0.4.10 libSDL3.so && \
            ln -sf libSDL3_ttf.so.0.2.2 libSDL3_ttf.so && \
            ln -sf libSDL3.so.0.4.10 libSDL3.so.0 && \
            ln -sf libSDL3_ttf.so.0.2.2 libSDL3_ttf.so.0)

        cat > "$BUILD_DIR/linux-aarch64-sdl3/README.txt" << EOF
$APP_NAME for Linux ARM64 (SDL3)

Version: 1.0
Architecture: aarch64

Installation:
1. Extract all files to a folder
2. Run ./$APP_NAME (make sure it is executable: chmod +x $APP_NAME)

Requirements:
- Linux aarch64 desktop (X11/Wayland, ALSA/PulseAudio) with glibc
- Bundled libSDL3 / libSDL3_ttf are loaded from the same folder

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && tar -czf "${APP_NAME}-Linux-aarch64-SDL3.tar.gz" "linux-aarch64-sdl3/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Linux-aarch64-SDL3.tar.gz"
        file "$BUILD_DIR/linux-aarch64-sdl3/${APP_NAME}"
    else
        echo "✗ Compilation failed for Linux ARM64 (SDL3)"
    fi
fi

# ============================================
# BUILD FOR WINDOWS ARM64 (SDL3 standalone)
# ============================================
if [ "$BUILD_WIN_ARM64_SDL3" = true ]; then
    echo ""
    echo "========================================"
    echo "Building for Windows ARM64 (SDL3)"
    echo "========================================"

    mkdir -p "$BUILD_DIR/windows-aarch64-sdl3"
    OUT_DIR="lib/aarch64-win64-sdl3"
    mkdir -p "$OUT_DIR"

    echo "Compiling for Windows ARM64 with fpc..."

    set +e
    PPC_CONFIG_PATH="$FPC_BINDIR" "$PPCA64" \
        -Paarch64 -Twin64 -WG -dUSE_SDL3 \
        -Fu"$SDL3_UNITS" \
        -Fu"/Users/pedro/fpcupdeluxe/fpc/units/aarch64-win64/fcl-base" \
        -Fl"$CROSS_LIB/aarch64-win64" \
        -FU"$OUT_DIR" \
        -o"$OUT_DIR/${SDL3_PROJECT_NAME}.exe" \
        "$SDL3_PROJECT_NAME.lpr"
    BUILD_RC=$?
    set -e

    if [ $BUILD_RC -eq 0 ] && [ -f "$OUT_DIR/${SDL3_PROJECT_NAME}.exe" ]; then
        echo "✓ Compilation successful for Windows ARM64 (SDL3)"

        cp "$OUT_DIR/${SDL3_PROJECT_NAME}.exe" "$BUILD_DIR/windows-aarch64-sdl3/${APP_NAME}.exe"

        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/windows-aarch64-sdl3/"
        fi

        # Bundle SDL3 DLLs alongside the executable
        cp "$CROSS_LIB/aarch64-win64/SDL3.dll" "$BUILD_DIR/windows-aarch64-sdl3/"
        cp "$CROSS_LIB/aarch64-win64/SDL3_ttf.dll" "$BUILD_DIR/windows-aarch64-sdl3/"

        mkdir -p "$BUILD_DIR/windows-aarch64-sdl3/installer"

        cat > "$BUILD_DIR/windows-aarch64-sdl3/README.txt" << EOF
$APP_NAME for Windows ARM64 (SDL3)

Version: 1.0
Architecture: aarch64 (ARM64)

Installation:
1. Extract all files to a folder
2. Run $APP_NAME.exe
3. (Optional) Create a desktop shortcut

Requirements:
- Windows 11 on ARM (or Windows 10 ARM64)
- ARM64 processor (Surface Pro X, etc.)

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

        cat > "$BUILD_DIR/windows-aarch64-sdl3/Launch.bat" << EOF
@echo off
cd /d "%~dp0"
start "" "%~dp0${APP_NAME}.exe"
EOF

        echo "Creating distribution package..."
        (cd "$BUILD_DIR" && zip -r "${APP_NAME}-Windows-aarch64-SDL3.zip" "windows-aarch64-sdl3/")

        echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Windows-aarch64-SDL3.zip"
        file "$BUILD_DIR/windows-aarch64-sdl3/${APP_NAME}.exe"
    else
        echo "✗ Compilation failed for Windows ARM64 (SDL3)"
    fi
fi

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""
echo "Output directory: $BUILD_DIR"
echo ""

# Show macOS results
if [ "$BUILD_MACOS" = true ] && [ -d "$BUILD_DIR/macos/${APP_NAME}.app" ]; then
    echo "macOS:"
    echo "  App Bundle: $BUILD_DIR/macos/${APP_NAME}.app"
    echo "  DMG: $BUILD_DIR/macos/${APP_NAME}-macOS.dmg"
    echo "  To run: open $BUILD_DIR/macos/${APP_NAME}.app"
    echo ""
fi

# Show Windows x86_64 results
if [ "$BUILD_WIN_X64" = true ] && [ -f "$BUILD_DIR/windows-x86_64/${APP_NAME}.exe" ]; then
    echo "Windows x86_64:"
    echo "  Executable: $BUILD_DIR/windows-x86_64/${APP_NAME}.exe"
    echo "  Package: $BUILD_DIR/${APP_NAME}-Windows-x86_64.zip"
    echo ""
fi

# Show Linux ARM64 results
if [ "$BUILD_LINUX_ARM64" = true ] && [ -f "$BUILD_DIR/linux-aarch64/${APP_NAME}" ]; then
    echo "Linux ARM64:"
    echo "  Executable: $BUILD_DIR/linux-aarch64/${APP_NAME}"
    echo "  Package: $BUILD_DIR/${APP_NAME}-Linux-aarch64.tar.gz"
    echo ""
fi

# Show Windows ARM64 results
if [ "$BUILD_WIN_ARM64" = true ] && [ -f "$BUILD_DIR/windows-aarch64/${APP_NAME}.exe" ]; then
    echo "Windows ARM64:"
    echo "  Executable: $BUILD_DIR/windows-aarch64/${APP_NAME}.exe"
    echo "  Package: $BUILD_DIR/${APP_NAME}-Windows-aarch64.zip"
    echo ""
fi

# Show macOS SDL3 results
if [ "$BUILD_MACOS_SDL3" = true ] && [ -f "$BUILD_DIR/macos-sdl3/${APP_NAME}" ]; then
    echo "macOS (SDL3 standalone):"
    echo "  Executable: $BUILD_DIR/macos-sdl3/${APP_NAME}"
    echo "  Package: $BUILD_DIR/${APP_NAME}-macOS-SDL3.tar.gz"
    echo ""
fi

# Show Linux ARM64 SDL3 results
if [ "$BUILD_LINUX_ARM64_SDL3" = true ] && [ -f "$BUILD_DIR/linux-aarch64-sdl3/${APP_NAME}" ]; then
    echo "Linux ARM64 (SDL3):"
    echo "  Executable: $BUILD_DIR/linux-aarch64-sdl3/${APP_NAME}"
    echo "  Package: $BUILD_DIR/${APP_NAME}-Linux-aarch64-SDL3.tar.gz"
    echo ""
fi

# Show Windows ARM64 SDL3 results
if [ "$BUILD_WIN_ARM64_SDL3" = true ] && [ -f "$BUILD_DIR/windows-aarch64-sdl3/${APP_NAME}.exe" ]; then
    echo "Windows ARM64 (SDL3):"
    echo "  Executable: $BUILD_DIR/windows-aarch64-sdl3/${APP_NAME}.exe"
    echo "  Package: $BUILD_DIR/${APP_NAME}-Windows-aarch64-SDL3.zip"
    echo ""
fi
