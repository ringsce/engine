#!/bin/bash

# Multi-Platform Build Script
# Builds for macOS and Windows using Lazarus lazbuild

set -e

echo "========================================"
echo "Multi-Platform Build Script (Lazarus)"
echo "========================================"
echo ""

# Configuration
PROJECT_DIR="/Users/pedro/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg"
APP_NAME="CardGame"
BUILD_DIR="$PROJECT_DIR/builds"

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
echo "3) Windows ARM64"
echo "4) All platforms"
read -p "Choice [1-4]: " PLATFORM_CHOICE

case $PLATFORM_CHOICE in
    1) BUILD_MACOS=true; BUILD_WINDOWS=false; WIN_TARGETS=() ;;
    2) BUILD_MACOS=false; BUILD_WINDOWS=true; WIN_TARGETS=("x86_64") ;;
    3) BUILD_MACOS=false; BUILD_WINDOWS=true; WIN_TARGETS=("aarch64") ;;
    4) BUILD_MACOS=true; BUILD_WINDOWS=true; WIN_TARGETS=("x86_64" "aarch64") ;;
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
    
    lazbuild \
        --cpu=aarch64 \
        --os=darwin \
        --widgetset=cocoa \
        --build-all \
        "$PROJECT_NAME.lpr"
    
    if [ $? -eq 0 ]; then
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
# BUILD FOR WINDOWS
# ============================================
if [ "$BUILD_WINDOWS" = true ]; then
    
    for TARGET in "${WIN_TARGETS[@]}"; do
        echo ""
        echo "========================================"
        echo "Building for Windows $TARGET"
        echo "========================================"
        
        # Create target directories
        mkdir -p "$BUILD_DIR/windows-${TARGET}"
    
        if [ "$TARGET" == "x86_64" ]; then
            echo "Compiling for Windows x86_64 with lazbuild..."
            
            lazbuild \
                --cpu=x86_64 \
                --os=win64 \
                --widgetset=win32 \
                --build-all \
                "$PROJECT_NAME.lpr"
            
        else
            echo "Compiling for Windows ARM64 with lazbuild..."
            
            lazbuild \
                --cpu=aarch64 \
                --os=win64 \
                --widgetset=win32 \
                --build-all \
                "$PROJECT_NAME.lpr" || {
                    echo ""
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo "❌ ARM64 compilation failed"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo ""
                    echo "Windows ARM64 cross-compilation may not be fully"
                    echo "configured. Use the x86_64 build which works on"
                    echo "Windows ARM64 via emulation."
                    echo ""
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo ""
                    continue
                }
        fi
        
        if [ $? -eq 0 ]; then
            echo "✓ Compilation successful for $TARGET"
            
            # Find the compiled executable
            if [ -f "${PROJECT_NAME}.exe" ]; then
                COMPILED_EXE="${PROJECT_NAME}.exe"
            elif [ -f "lib/${TARGET}-win64/${PROJECT_NAME}.exe" ]; then
                COMPILED_EXE="lib/${TARGET}-win64/${PROJECT_NAME}.exe"
            else
                echo "❌ Could not find compiled .exe file"
                continue
            fi
            
            # Copy executable
            cp "$COMPILED_EXE" "$BUILD_DIR/windows-${TARGET}/${APP_NAME}.exe"
            
            # Copy assets
            if [ -d "assets" ]; then
                echo "Copying assets..."
                cp -r assets "$BUILD_DIR/windows-${TARGET}/"
            fi
            
            # Create installer resources folder
            mkdir -p "$BUILD_DIR/windows-${TARGET}/installer"
            
            # Create README
            cat > "$BUILD_DIR/windows-${TARGET}/README.txt" << EOF
$APP_NAME for Windows

Version: 1.0
Architecture: $TARGET

Installation:
1. Extract all files to a folder
2. Run $APP_NAME.exe
3. (Optional) Create a desktop shortcut

Requirements:
- Windows 10 version 1809 or later
$([ "$TARGET" == "aarch64" ] && echo "- ARM64 processor (Surface Pro X, etc.)")

For issues or support, visit:
https://github.com/yourusername/cardgame

EOF

            # Create batch file for easy launch
            cat > "$BUILD_DIR/windows-${TARGET}/Launch.bat" << 'EOF'
@echo off
cd /d "%~dp0"
start "" "%~dp0CardGame.exe"
EOF

            # Create distribution package
            echo "Creating distribution package..."
            cd "$BUILD_DIR"
            zip -r "${APP_NAME}-Windows-${TARGET}.zip" "windows-${TARGET}/"
            cd "$PROJECT_DIR"
            
            echo "✓ Distribution package: $BUILD_DIR/${APP_NAME}-Windows-${TARGET}.zip"
        else
            echo "✗ Compilation failed for $TARGET"
        fi
    done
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

# Show Windows results
if [ "$BUILD_WINDOWS" = true ]; then
    for TARGET in "${WIN_TARGETS[@]}"; do
        if [ -f "$BUILD_DIR/windows-${TARGET}/${APP_NAME}.exe" ]; then
            echo "Windows $TARGET:"
            echo "  Executable: $BUILD_DIR/windows-${TARGET}/${APP_NAME}.exe"
            echo "  Package: $BUILD_DIR/${APP_NAME}-Windows-${TARGET}.zip"
            echo ""
            file "$BUILD_DIR/windows-${TARGET}/${APP_NAME}.exe"
            echo ""
        fi
    done
    
    echo "To test on Windows:"
    echo "  1. Transfer the .zip file to a Windows PC"
    echo "  2. Extract the archive"
    echo "  3. Run ${APP_NAME}.exe or Launch.bat"
    echo ""
fi