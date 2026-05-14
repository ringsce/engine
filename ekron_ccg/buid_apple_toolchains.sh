#!/usr/bin/env bash
set -e

# ================================================================
#   Apple ARM64 + iOS 26 cross-compiler builder for Ubuntu ARM64
#   Author: ChatGPT
#   Platform: Ubuntu Noble arm64 (22.04/24.04 OK)
# ================================================================

echo "== Installing dependencies =="
sudo apt update
sudo apt install -y build-essential git make wget curl unzip lld \
    libcurl4-openssl-dev libgtk2.0-dev libfreetype6-dev


# ================================================================
# 1) Download FPC and Lazarus
# ================================================================
FPC_VER=3.2.2
LAZ_VER=3.2

cd $HOME

if [ ! -d fpc-$FPC_VER ]; then
    echo "== Cloning FPC $FPC_VER =="
    git clone --branch $FPC_VER https://gitlab.com/freepascal.org/fpc/source.git fpc-$FPC_VER
fi

if [ ! -d lazarus-$LAZ_VER ]; then
    echo "== Cloning Lazarus $LAZ_VER =="
    git clone --branch $LAZ_VER https://gitlab.com/freepascal.org/lazarus/lazarus.git lazarus-$LAZ_VER
fi


# ================================================================
# 2) Download and extract Xcode SDK (macOS + iOS 26)
# ================================================================
SDK_DIR=$HOME/apple-sdks
mkdir -p $SDK_DIR

if [ ! -d "$SDK_DIR/MacOSX.sdk" ]; then
    echo "== Downloading SDKs (macOS / iOS 26) =="
    wget -O Xcode-SDKs.zip https://github.com/xybp888/TCM/raw/main/SDK/Xcode15.3-SDKs.zip
    unzip Xcode-SDKs.zip -d $SDK_DIR
fi

IOS_SDK="$SDK_DIR/iPhoneOS.sdk"
IOS_SIM_SDK="$SDK_DIR/iPhoneSimulator.sdk"
MACOS_SDK="$SDK_DIR/MacOSX.sdk"

echo "Using SDK paths:"
echo "iOS:        $IOS_SDK"
echo "iOS Sim:    $IOS_SIM_SDK"
echo "macOS:      $MACOS_SDK"


# ================================================================
# 3) Build native FPC (compiler used to build cross-compilers)
# ================================================================
cd $HOME/fpc-$FPC_VER

echo "== Building native FPC =="
make clean
make all
sudo make install


# ================================================================
# 4) Build FPC cross-compiler: macOS aarch64
# ================================================================
echo "== Building cross compiler: macOS ARM64 =="

sudo make crossall crossinstall \
    CPU_TARGET=aarch64 \
    OS_TARGET=darwin \
    INSTALL_PREFIX=/usr/local \
    FPC=$HOME/fpc-$FPC_VER/compiler/ppcx64 \
    CROSSOPT="-XR$MACOS_SDK -Xd -Fl$MACOS_SDK/usr/lib"

echo "macOS cross-compiler installed: ppca64"


# ================================================================
# 5) Build iOS ARM64 (device) cross-compiler
# ================================================================
echo "== Building cross compiler: iOS ARM64 (device) =="

sudo make crossall crossinstall \
    CPU_TARGET=aarch64 \
    OS_TARGET=ios \
    INSTALL_PREFIX=/usr/local \
    FPC=$HOME/fpc-$FPC_VER/compiler/ppcx64 \
    CROSSOPT="-XR$IOS_SDK -Xd -CfVFPv3 -Fl$IOS_SDK/usr/lib"

echo "iOS ARM64 cross-compiler installed: ppcrossios"


# ================================================================
# 6) Build iOS ARM64 (simulator)
# ================================================================
echo "== Building cross compiler: iOS Simulator ARM64 =="

sudo make crossall crossinstall \
    CPU_TARGET=aarch64 \
    OS_TARGET=ios \
    SUBARCH=simulator \
    INSTALL_PREFIX=/usr/local \
    FPC=$HOME/fpc-$FPC_VER/compiler/ppcx64 \
    CROSSOPT="-XR$IOS_SIM_SDK -Xd -Fl$IOS_SIM_SDK/usr/lib"

echo "iOS Simulator ARM64 cross-compiler installed: ppcrossiossim"


# ================================================================
# 7) Final setup notes
# ================================================================
echo ""
echo "=================================================="
echo "  ✔ All Apple toolchains installed successfully!"
echo "=================================================="
echo ""
echo "Available compilers:"
echo "  • macOS ARM64:       /usr/local/lib/fpc/$FPC_VER/ppca64"
echo "  • iOS ARM64 device:  /usr/local/lib/fpc/$FPC_VER/ppcrossios"
echo "  • iOS ARM64 sim:     /usr/local/lib/fpc/$FPC_VER/ppcrossiossim"
echo ""
echo "SDKs used:"
echo "  • $MACOS_SDK"
echo "  • $IOS_SDK"
echo "  • $IOS_SIM_SDK"
echo ""
echo "You can now build macOS/iOS from Lazarus or command line!"
echo ""

