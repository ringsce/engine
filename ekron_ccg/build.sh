#!/bin/bash

echo "========================================"
echo "Building with Cocoa widgetset"
echo "========================================"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/projects"
PROJECT_NAME="ccg"
APP_NAME="CCG"

cd "$PROJECT_DIR"

# Clean
echo "Cleaning..."
rm -rf lib/
rm -f "$PROJECT_NAME"
rm -rf "$APP_NAME.app"

# Create directories
mkdir -p lib/aarch64-darwin

# Compile with lazbuild (Cocoa is the only LCL widgetset available for aarch64-darwin)
echo "Compiling with Cocoa widgetset..."

/Applications/lazarus/lazbuild \
  --cpu=aarch64 \
  --os=darwin \
  --widgetset=cocoa \
  --build-all \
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
    <string>com.ekron.ccg</string>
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
