#!/bin/bash

# Lazarus Android Development Setup Script
# Sets up Lazarus IDE for Android ARM64 cross-compilation

set -e

echo "========================================"
echo "Lazarus Android Setup"
echo "========================================"
echo ""

# Detect OS
if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    OS="linux"
elif [[ "$OSTYPE" == "darwin"* ]]; then
    OS="macos"
else
    echo "Unsupported OS: $OSTYPE"
    exit 1
fi

echo "Detected OS: $OS"
echo ""

# Installation paths
INSTALL_DIR="$HOME/lazarus-android"
ANDROID_SDK="$HOME/Android/Sdk"
ANDROID_NDK="$ANDROID_SDK/ndk/25.1.8937393"

echo "Step 1: Install Android SDK/NDK"
echo "================================"
echo ""

if [ ! -d "$ANDROID_SDK" ]; then
    echo "Android SDK not found. Installing..."
    
    if [ "$OS" == "linux" ]; then
        # Install Android SDK command line tools
        mkdir -p "$ANDROID_SDK"
        cd "$ANDROID_SDK"
        
        wget https://dl.google.com/android/repository/commandlinetools-linux-9477386_latest.zip
        unzip commandlinetools-linux-9477386_latest.zip -d cmdline-tools
        rm commandlinetools-linux-9477386_latest.zip
        
        # Accept licenses
        yes | "$ANDROID_SDK/cmdline-tools/bin/sdkmanager" --sdk_root="$ANDROID_SDK" --licenses
        
        # Install required packages
        "$ANDROID_SDK/cmdline-tools/bin/sdkmanager" --sdk_root="$ANDROID_SDK" \
            "platform-tools" \
            "platforms;android-33" \
            "build-tools;33.0.0" \
            "ndk;25.1.8937393"
            
        echo "✓ Android SDK installed"
    else
        echo "Please install Android Studio from: https://developer.android.com/studio"
        echo "Or install SDK manually from: https://developer.android.com/studio#command-tools"
        read -p "Press Enter after installing Android SDK..."
    fi
else
    echo "✓ Android SDK found at: $ANDROID_SDK"
fi

if [ ! -d "$ANDROID_NDK" ]; then
    echo "Installing Android NDK..."
    "$ANDROID_SDK/cmdline-tools/bin/sdkmanager" --sdk_root="$ANDROID_SDK" "ndk;25.1.8937393"
fi

echo ""
echo "Step 2: Install FPC with Android support"
echo "========================================="
echo ""

# Check if FPC is installed
if ! command -v fpc &> /dev/null; then
    echo "FPC not found. Installing..."
    
    if [ "$OS" == "linux" ]; then
        sudo apt update
        sudo apt install -y fpc fpc-source build-essential
    elif [ "$OS" == "macos" ]; then
        brew install fpc
    fi
    
    echo "✓ FPC installed"
else
    echo "✓ FPC already installed: $(fpc -iV)"
fi

echo ""
echo "Step 3: Build FPC Android cross-compiler"
echo "========================================="
echo ""

FPC_SRC="/usr/share/fpcsrc"
if [ "$OS" == "macos" ]; then
    FPC_SRC="/usr/local/share/fpcsrc"
fi

if [ ! -d "$FPC_SRC" ]; then
    echo "FPC source not found. Please install fpc-source package."
    exit 1
fi

cd "$FPC_SRC"

echo "Building FPC Android ARM64 cross-compiler..."
echo "This may take 10-20 minutes..."
echo ""

# Build cross-compiler for Android ARM64
sudo make crossinstall \
    OS_TARGET=android \
    CPU_TARGET=aarch64 \
    CROSSBINDIR="$ANDROID_NDK/toolchains/llvm/prebuilt/linux-x86_64/bin" \
    BINUTILSPREFIX=aarch64-linux-android- \
    INSTALL_PREFIX=/usr/local

echo "✓ Android cross-compiler built"
echo ""

echo "Step 4: Configure Lazarus for Android"
echo "======================================"
echo ""

LAZARUS_CONFIG="$HOME/.lazarus"
mkdir -p "$LAZARUS_CONFIG"

# Create Lazarus Android configuration
cat > "$LAZARUS_CONFIG/android-config.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<CONFIG>
  <EnvironmentOptions>
    <Android>
      <SDKPath Value="$ANDROID_SDK"/>
      <NDKPath Value="$ANDROID_NDK"/>
      <Platform Value="android-28"/>
      <BuildTools Value="33.0.0"/>
    </Android>
  </EnvironmentOptions>
  <CompilerOptions>
    <Target>
      <OS Value="android"/>
      <CPU Value="aarch64"/>
    </Target>
    <SearchPaths>
      <OtherUnitFiles Value="/usr/local/lib/fpc/3.2.2/units/aarch64-android"/>
    </SearchPaths>
    <CodeGeneration>
      <TargetProcessor Value="ARMV8"/>
    </CodeGeneration>
    <Linking>
      <Options>
        <LinkerOptions Value="-XPaarch64-linux-android-"/>
      </Options>
    </Linking>
  </CompilerOptions>
</CONFIG>
EOF

echo "✓ Lazarus configured for Android"
echo ""

echo "Step 5: Set up environment variables"
echo "====================================="
echo ""

ENV_FILE="$HOME/.bashrc"
if [ "$OS" == "macos" ]; then
    ENV_FILE="$HOME/.zshrc"
fi

# Add environment variables if not already present
if ! grep -q "ANDROID_SDK" "$ENV_FILE"; then
    cat >> "$ENV_FILE" << EOF

# Android Development
export ANDROID_SDK="$ANDROID_SDK"
export ANDROID_NDK="$ANDROID_NDK"
export PATH="\$PATH:\$ANDROID_SDK/platform-tools"
export PATH="\$PATH:\$ANDROID_SDK/build-tools/33.0.0"
EOF
    echo "✓ Environment variables added to $ENV_FILE"
    echo "  Please run: source $ENV_FILE"
else
    echo "✓ Environment variables already configured"
fi

echo ""
echo "========================================"
echo "Setup Complete!"
echo "========================================"
echo ""
echo "Configuration summary:"
echo "  Android SDK: $ANDROID_SDK"
echo "  Android NDK: $ANDROID_NDK"
echo "  FPC Source:  $FPC_SRC"
echo ""
echo "Next steps:"
echo "  1. Restart your terminal or run: source $ENV_FILE"
echo "  2. Open Lazarus IDE"
echo "  3. Go to Tools > Options > Environment > Files"
echo "  4. Set Android SDK path: $ANDROID_SDK"
echo "  5. Set Android NDK path: $ANDROID_NDK"
echo ""
echo "To build for Android:"
echo "  cd /Users/pedro/Projects/ekron_ccg/projects"
echo "  chmod +x build-android.sh"
echo "  ./build-android.sh"
echo ""
echo "To test on device:"
echo "  1. Enable USB debugging on your Android device"
echo "  2. Connect device via USB"
echo "  3. Run: adb devices (should see your device)"
echo "  4. Run: adb install android-build/CardGame.apk"
echo ""
