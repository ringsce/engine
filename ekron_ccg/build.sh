#!/bin/bash

echo "========================================"
echo "Building with Carbon widgetset"
echo "========================================"

PROJECT_DIR="/Users/pedro/Projects/ekron_ccg/projects"
PROJECT_NAME="ccg"
APP_NAME="Blackjack"

cd "$PROJECT_DIR"

# Clean
echo "Cleaning..."
rm -rf lib/
rm -f "$PROJECT_NAME"
rm -rf "$APP_NAME.app"

# Create directories
mkdir -p lib/aarch64-darwin

# Compile with CARBON instead of COCOA
echo "Compiling with Carbon widgetset..."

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
  -kCarbon \
  -k-framework \
  -kAppKit \
  -dLCL \
  -dLCLcarbon \
  -Fu"$PROJECT_DIR" \
  -Fu/Applications/lazarus/lcl/units/aarch64-darwin/carbon \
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
cp "$PROJECT_NAME" "$APP_NAME.app/Contents/MacOS/$APP_NAME"
chmod +x "$APP_NAME.app/Contents/MacOS/$APP_NAME"

cat > "$APP_NAME.app/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.ekron.blackjack</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>10.7</string>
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
echo "To run: open $APP_NAME.app"
echo ""
