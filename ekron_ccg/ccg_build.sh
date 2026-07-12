#!/bin/bash

echo "========================================"
echo "Building macOS Application with Assets"
echo "========================================"

PROJECT_DIR="/Users/pedro/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg"
APP_NAME="CCG"

cd "$PROJECT_DIR"

# Clean
echo "Cleaning previous builds..."
rm -rf lib/
rm -f "$PROJECT_NAME"
rm -rf "$APP_NAME.app"

# Create directories
echo "Creating output directories..."
mkdir -p lib/aarch64-darwin

# Create assets folder structure if it doesn't exist
echo "Setting up assets folder..."
mkdir -p assets/cards
mkdir -p assets/backgrounds
mkdir -p assets/sounds

# Create placeholder files for testing
if [ ! -f "assets/cards/card_back.png" ]; then
    echo "Creating placeholder asset files..."
    # Note: You'll need to add actual image files here
    touch assets/cards/card_back.png
    touch assets/backgrounds/table.png
fi

# Compile
echo "Compiling executable..."

/usr/local/bin/fpc \
  -MObjFPC \
  -Scghi \
  -O2 \
  -gw \
  -gl \
  -WM11.0 \
  -Paarch64 \
  -Tdarwin \
  -k-framework \
  -kCocoa \
  -k-framework \
  -kUserNotifications \
  -k-framework \
  -kAppKit \
  -dLCL \
  -dLCLcocoa \
  -dNO_SDL_RENDERER \
  -Fu"$PROJECT_DIR" \
  -Fu/Applications/lazarus/lcl/units/aarch64-darwin/cocoa \
  -Fu/Applications/lazarus/lcl/units/aarch64-darwin \
  -Fu/Applications/lazarus/components/lazutils/lib/aarch64-darwin \
  -Fu/Applications/lazarus/packager/units/aarch64-darwin \
  -FU"$PROJECT_DIR/lib/aarch64-darwin/" \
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

echo ""
echo "Creating .app bundle..."
mkdir -p "$APP_NAME.app/Contents/MacOS"
mkdir -p "$APP_NAME.app/Contents/Resources"

# Copy executable
cp "$PROJECT_NAME" "$APP_NAME.app/Contents/MacOS/$APP_NAME"
chmod +x "$APP_NAME.app/Contents/MacOS/$APP_NAME"

# Copy assets folder into Resources
echo "Copying assets to app bundle..."
if [ -d "assets" ]; then
    cp -r assets "$APP_NAME.app/Contents/Resources/"
    echo "Assets copied to: $APP_NAME.app/Contents/Resources/assets"
fi

# Create Info.plist
cat > "$APP_NAME.app/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.ekron.ccg</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "APPL????" > "$APP_NAME.app/Contents/PkgInfo"

echo ""
echo "========================================"
echo "Build successful!"
echo "========================================"
echo ""
echo "Application: $APP_NAME.app"
echo "Assets location: $APP_NAME.app/Contents/Resources/assets"
echo ""
echo "To run: open $APP_NAME.app"
echo ""
echo "Assets folder structure:"
tree -L 2 "$APP_NAME.app/Contents/Resources/assets" 2>/dev/null || ls -la "$APP_NAME.app/Contents/Resources/assets"
