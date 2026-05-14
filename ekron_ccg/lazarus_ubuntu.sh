#!/bin/bash

# Ubuntu ARM64 Native Build Script
# For building on Ubuntu ARM64 devices (like Raspberry Pi 4, ARM servers, etc.)

set -e

echo "========================================"
echo "Ubuntu ARM64 Build"
echo "========================================"
echo ""

PROJECT_DIR="/home/$(whoami)/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg"
APP_NAME="CardGame"

cd "$PROJECT_DIR"

# Check for required packages
echo "Checking dependencies..."

MISSING_DEPS=()

if ! command -v fpc &> /dev/null; then
    MISSING_DEPS+=("fpc")
fi

if ! dpkg -l | grep -q "fp-units-gfx"; then
    MISSING_DEPS+=("fp-units-gfx")
fi

if ! dpkg -l | grep -q "lcl-gtk2"; then
    MISSING_DEPS+=("lcl-gtk2")
fi

if [ ${#MISSING_DEPS[@]} -gt 0 ]; then
    echo "Missing dependencies: ${MISSING_DEPS[*]}"
    echo "Installing..."
    sudo apt update
    sudo apt install -y fpc lazarus lcl lcl-gtk2 fp-units-gfx fp-units-gtk2 \
        libgtk2.0-dev libgdk-pixbuf2.0-dev libpango1.0-dev libcairo2-dev
fi

echo "✓ All dependencies installed"
echo ""

# Clean previous build
echo "Cleaning previous builds..."
rm -rf lib/aarch64-linux
rm -f "$PROJECT_NAME"
mkdir -p lib/aarch64-linux

echo "Compiling for Ubuntu ARM64..."

# Compile with GTK2 backend (most compatible on ARM Linux)
fpc \
  -MObjFPC \
  -Scghi \
  -O2 \
  -gw \
  -gl \
  -Tlinux \
  -Paarch64 \
  -WG \
  -dLCL \
  -dLCLgtk2 \
  -Fu"$PROJECT_DIR" \
  -Fu/usr/lib/lazarus/lcl/units/aarch64-linux/gtk2 \
  -Fu/usr/lib/lazarus/lcl/units/aarch64-linux \
  -Fu/usr/lib/lazarus/components/lazutils/lib/aarch64-linux \
  -Fu/usr/lib/lazarus/packager/units/aarch64-linux \
  -FU"$PROJECT_DIR/lib/aarch64-linux/" \
  -FE"$PROJECT_DIR/" \
  -o"$PROJECT_DIR/$PROJECT_NAME" \
  "$PROJECT_NAME.lpr"

if [ $? -ne 0 ]; then
    echo ""
    echo "========================================"
    echo "Compilation FAILED!"
    echo "========================================"
    exit 1
fi

echo "✓ Compilation successful"
echo ""

# Make executable
chmod +x "$PROJECT_NAME"

# Create desktop entry
echo "Creating desktop entry..."

DESKTOP_FILE="$HOME/.local/share/applications/$APP_NAME.desktop"
mkdir -p "$HOME/.local/share/applications"

cat > "$DESKTOP_FILE" << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=$APP_NAME
Comment=Card Game
Exec=$PROJECT_DIR/$PROJECT_NAME
Icon=$PROJECT_DIR/assets/icon.png
Terminal=false
Categories=Game;
EOF

echo "✓ Desktop entry created"
echo ""

# Create app icon if it doesn't exist
if [ ! -f "assets/icon.png" ]; then
    echo "Note: Add an icon.png to assets/ folder for app icon"
fi

# Copy assets if building for distribution
if [ "$1" == "--dist" ]; then
    echo "Creating distribution package..."
    
    DIST_DIR="$PROJECT_DIR/dist-ubuntu-arm64"
    rm -rf "$DIST_DIR"
    mkdir -p "$DIST_DIR"
    
    # Copy executable
    cp "$PROJECT_NAME" "$DIST_DIR/"
    
    # Copy assets
    if [ -d "assets" ]; then
        cp -r assets "$DIST_DIR/"
    fi
    
    # Create install script
    cat > "$DIST_DIR/install.sh" << 'INSTALLEOF'
#!/bin/bash
echo "Installing Card Game..."
mkdir -p ~/.local/share/applications
mkdir -p ~/.local/share/cardgame
cp -r * ~/.local/share/cardgame/
cat > ~/.local/share/applications/CardGame.desktop << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Card Game
Exec=$HOME/.local/share/cardgame/ccg
Icon=$HOME/.local/share/cardgame/assets/icon.png
Terminal=false
Categories=Game;
EOF
chmod +x ~/.local/share/cardgame/ccg
echo "Installation complete!"
echo "You can now launch Card Game from your applications menu"
INSTALLEOF
    
    chmod +x "$DIST_DIR/install.sh"
    
    # Create archive
    cd "$PROJECT_DIR"
    tar -czf "CardGame-Ubuntu-ARM64.tar.gz" -C dist-ubuntu-arm64 .
    
    echo "✓ Distribution package created: CardGame-Ubuntu-ARM64.tar.gz"
fi

echo ""
echo "========================================"
echo "Build Complete!"
echo "========================================"
echo ""
echo "Executable: $PROJECT_DIR/$PROJECT_NAME"
echo ""
echo "To run:"
echo "  ./$PROJECT_NAME"
echo ""
echo "To run with debug output:"
echo "  ./$PROJECT_NAME 2>&1 | tee debug.log"
echo ""
echo "To create distribution package:"
echo "  ./build-ubuntu-arm64.sh --dist"
echo ""

# Show file info
file "$PROJECT_NAME"
ls -lh "$PROJECT_NAME"
