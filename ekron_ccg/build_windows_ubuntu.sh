#!/bin/bash

# Windows Cross-Compilation Build Script for Ubuntu
# Builds Windows AMD64 and ARM64 executables

set -e

echo "========================================"
echo "Windows Cross-Compilation from Ubuntu"
echo "========================================"
echo ""

# Configuration
PROJECT_DIR="$HOME/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg"
APP_NAME="CardGame"
BUILD_DIR="$PROJECT_DIR/windows-build"

cd "$PROJECT_DIR"

# Check for FPC
if ! command -v fpc &> /dev/null; then
    echo "Installing Free Pascal Compiler..."
    sudo apt update
    sudo apt install -y fpc fpc-source
fi

echo "FPC Version: $(fpc -iV)"
echo ""

# Select target architecture
echo "Select Windows target architecture:"
echo "1) x86_64 (AMD64) - Standard Windows PCs"
echo "2) aarch64 (ARM64) - Windows on ARM"
echo "3) i386 (x86) - Legacy 32-bit Windows"
echo "4) All architectures"
read -p "Choice [1-4]: " ARCH_CHOICE

case $ARCH_CHOICE in
    1) TARGETS=("x86_64") ;;
    2) TARGETS=("aarch64") ;;
    3) TARGETS=("i386") ;;
    4) TARGETS=("x86_64" "aarch64" "i386") ;;
    *) echo "Invalid choice"; exit 1 ;;
esac

# Install cross-compilation tools
echo ""
echo "Checking cross-compilation tools..."

MISSING_TOOLS=()

if [[ " ${TARGETS[@]} " =~ " x86_64 " ]]; then
    if ! command -v x86_64-w64-mingw32-gcc &> /dev/null; then
        MISSING_TOOLS+=("mingw-w64")
    fi
fi

if [[ " ${TARGETS[@]} " =~ " i386 " ]]; then
    if ! command -v i686-w64-mingw32-gcc &> /dev/null; then
        MISSING_TOOLS+=("mingw-w64")
    fi
fi

if [ ${#MISSING_TOOLS[@]} -gt 0 ]; then
    echo "Installing cross-compilation tools..."
    sudo apt update
    sudo apt install -y mingw-w64 binutils-mingw-w64 gcc-mingw-w64
fi

echo "✓ Cross-compilation tools ready"
echo ""

# Clean previous builds (preserve the folder itself)
echo "Cleaning previous builds..."
mkdir -p "$BUILD_DIR"
rm -rf "$BUILD_DIR"/*

for TARGET in "${TARGETS[@]}"; do
    echo ""
    echo "========================================"
    echo "Building for Windows $TARGET"
    echo "========================================"
    
    # Set up target-specific variables
    case $TARGET in
        x86_64)
            FPC_TARGET="x86_64-win64"
            FPC_CPU="x86_64"
            BINUTILS_PREFIX="x86_64-w64-mingw32-"
            FPC_UNITS="/usr/lib/fpc/$(fpc -iV)/units/${FPC_TARGET}"
            ;;
        aarch64)
            FPC_TARGET="aarch64-win64"
            FPC_CPU="aarch64"
            BINUTILS_PREFIX="aarch64-w64-mingw32-"
            FPC_UNITS="/usr/lib/fpc/$(fpc -iV)/units/${FPC_TARGET}"
            ;;
        i386)
            FPC_TARGET="i386-win32"
            FPC_CPU="i386"
            BINUTILS_PREFIX="i686-w64-mingw32-"
            FPC_UNITS="/usr/lib/fpc/$(fpc -iV)/units/${FPC_TARGET}"
            ;;
    esac
    
    # Create target directories
    mkdir -p "lib/${FPC_TARGET}"
    mkdir -p "$BUILD_DIR/${TARGET}"
    
    # Check for cross-compiler units
    if [ ! -d "$FPC_UNITS/rtl" ]; then
        echo ""
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        echo "⚠️  Windows $TARGET cross-compiler units not found"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        echo ""
        echo "Expected location: $FPC_UNITS"
        echo ""
        echo "Building FPC cross-compiler for $TARGET..."
        echo "This may take 10-15 minutes..."
        echo ""
        
        if [ ! -d "/usr/share/fpcsrc/$(fpc -iV)" ]; then
            echo "FPC source not found. Installing..."
            sudo apt update
            sudo apt install -y fpc-source
        fi
        
        cd /usr/share/fpcsrc/$(fpc -iV)
        
        sudo make crossinstall \
            OS_TARGET=win64 \
            CPU_TARGET=${FPC_CPU} \
            CROSSBINDIR=/usr/bin \
            BINUTILSPREFIX=${BINUTILS_PREFIX} \
            INSTALL_PREFIX=/usr || {
                echo ""
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo "❌ Cross-compiler build failed for $TARGET"
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo ""
                echo "Skipping $TARGET build..."
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo ""
                cd "$PROJECT_DIR"
                continue
            }
        
        cd "$PROJECT_DIR"
        echo "✓ Cross-compiler built successfully"
    fi
    
    echo "Compiling for Windows $TARGET..."
    echo "Using units from: $FPC_UNITS"
    
    # Compile
    fpc \
        -Twin64 \
        -P${FPC_CPU} \
        -WG \
        -MObjFPC \
        -Scghi \
        -O2 \
        -gl \
        -XX \
        -CX \
        -dLCL \
        -dLCLwin32 \
        -Fu"$PROJECT_DIR" \
        -Fu"$FPC_UNITS/rtl" \
        -FU"$PROJECT_DIR/lib/${FPC_TARGET}/" \
        -FE"$BUILD_DIR/${TARGET}/" \
        -o"$BUILD_DIR/${TARGET}/${APP_NAME}.exe" \
        "$PROJECT_NAME.lpr"
    
    if [ $? -eq 0 ]; then
        echo "✓ Compilation successful for $TARGET"
        
        # Strip executable
        if command -v ${BINUTILS_PREFIX}strip &> /dev/null; then
            ${BINUTILS_PREFIX}strip "$BUILD_DIR/${TARGET}/${APP_NAME}.exe"
            echo "✓ Executable stripped"
        fi
        
        # Copy assets
        if [ -d "assets" ]; then
            echo "Copying assets..."
            cp -r assets "$BUILD_DIR/${TARGET}/"
        fi
        
        # Copy required DLLs
        echo "Copying Windows DLLs..."
        
        # Find mingw DLLs
        if [ "$TARGET" == "x86_64" ]; then
            DLL_PATH="/usr/x86_64-w64-mingw32/lib"
        elif [ "$TARGET" == "i386" ]; then
            DLL_PATH="/usr/i686-w64-mingw32/lib"
        fi
        
        # Copy common DLLs if they exist
        for dll in libgcc_s_seh-1.dll libwinpthread-1.dll libstdc++-6.dll; do
            if [ -f "$DLL_PATH/$dll" ]; then
                cp "$DLL_PATH/$dll" "$BUILD_DIR/${TARGET}/" || true
            fi
        done
        
        # Create README
        cat > "$BUILD_DIR/${TARGET}/README.txt" << EOF
$APP_NAME for Windows

Version: 1.0
Architecture: $TARGET
Built on: $(date)

Installation:
1. Extract all files to a folder
2. Run $APP_NAME.exe
3. Optional: Create a desktop shortcut

Requirements:
- Windows 10 version 1809 or later (64-bit)
$([ "$TARGET" == "aarch64" ] && echo "- ARM64 processor (Surface Pro X, Snapdragon PCs)")
$([ "$TARGET" == "i386" ] && echo "- 32-bit or 64-bit Windows")

Troubleshooting:
- If the app doesn't start, install Visual C++ Redistributable
- Windows SmartScreen may warn about unsigned apps - click "More info" > "Run anyway"
- For ARM64: Ensure you're running Windows 11 ARM or Windows 10 ARM 21H2+

Support:
https://github.com/yourusername/cardgame

EOF

        # Create launch scripts
        cat > "$BUILD_DIR/${TARGET}/Launch.bat" << 'EOF'
@echo off
cd /d "%~dp0"
start "" "%~dp0CardGame.exe"
EOF

        cat > "$BUILD_DIR/${TARGET}/Launch-Debug.bat" << 'EOF'
@echo off
cd /d "%~dp0"
"%~dp0CardGame.exe"
pause
EOF

        # Create installer script (NSIS format)
        cat > "$BUILD_DIR/${TARGET}/installer.nsi" << EOF
!define APP_NAME "$APP_NAME"
!define APP_VERSION "1.0"
!define APP_PUBLISHER "Ekron Games"
!define APP_ARCH "$TARGET"

Name "\${APP_NAME}"
OutFile "${APP_NAME}-Setup-${TARGET}.exe"
InstallDir "\$PROGRAMFILES64\\${APP_NAME}"
RequestExecutionLevel admin

Page directory
Page instfiles

Section "Install"
  SetOutPath "\$INSTDIR"
  File /r "${TARGET}\\*.*"
  
  CreateDirectory "\$SMPROGRAMS\\\${APP_NAME}"
  CreateShortCut "\$SMPROGRAMS\\\${APP_NAME}\\\${APP_NAME}.lnk" "\$INSTDIR\\${APP_NAME}.exe"
  CreateShortCut "\$DESKTOP\\\${APP_NAME}.lnk" "\$INSTDIR\\${APP_NAME}.exe"
  
  WriteUninstaller "\$INSTDIR\\Uninstall.exe"
  WriteRegStr HKLM "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\\${APP_NAME}" "DisplayName" "\${APP_NAME}"
  WriteRegStr HKLM "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\\${APP_NAME}" "UninstallString" "\$INSTDIR\\Uninstall.exe"
SectionEnd

Section "Uninstall"
  Delete "\$INSTDIR\\*.*"
  RMDir "\$INSTDIR"
  Delete "\$SMPROGRAMS\\\${APP_NAME}\\*.*"
  RMDir "\$SMPROGRAMS\\\${APP_NAME}"
  Delete "\$DESKTOP\\\${APP_NAME}.lnk"
  DeleteRegKey HKLM "Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\\${APP_NAME}"
SectionEnd
EOF

        # Create distribution package
        echo "Creating distribution package..."
        cd "$BUILD_DIR"
        zip -r "${APP_NAME}-Windows-${TARGET}.zip" "${TARGET}/"
        cd "$PROJECT_DIR"
        
        echo "✓ Package: $BUILD_DIR/${APP_NAME}-Windows-${TARGET}.zip"
        
        # Show file info
        file "$BUILD_DIR/${TARGET}/${APP_NAME}.exe"
        ls -lh "$BUILD_DIR/${TARGET}/${APP_NAME}.exe"
        
    else
        echo "✗ Compilation failed for $TARGET"
    fi
done

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""
echo "Output directory: $BUILD_DIR"
echo ""

for TARGET in "${TARGETS[@]}"; do
    if [ -f "$BUILD_DIR/${TARGET}/${APP_NAME}.exe" ]; then
        echo "Windows $TARGET:"
        echo "  Executable: $BUILD_DIR/${TARGET}/${APP_NAME}.exe"
        echo "  Package: $BUILD_DIR/${APP_NAME}-Windows-${TARGET}.zip"
        echo "  Size: $(du -h "$BUILD_DIR/${TARGET}/${APP_NAME}.exe" | cut -f1)"
        echo ""
    fi
done

echo "To create installer (optional):"
echo "  1. Install NSIS: sudo apt install nsis"
echo "  2. Run: makensis $BUILD_DIR/x86_64/installer.nsi"
echo ""
echo "To test:"
echo "  1. Transfer .zip to Windows PC"
echo "  2. Extract and run ${APP_NAME}.exe"
echo ""
echo "Windows ARM64 testing:"
echo "  - Surface Pro X / Windows Dev Kit"
echo "  - Windows 11 ARM VM"
echo "  - Windows on ARM Insider builds"
echo ""