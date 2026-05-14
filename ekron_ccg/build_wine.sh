#!/bin/bash
################################################################################
# Ekron CCG - Universal Build System for Linux
# Supports: Native Linux, Cross-compile to Windows, Wine testing, Proton packaging
################################################################################

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_NAME="EkronCCG"
PROJECT_FILE="EkronCCG.lpr"
PROJECT_LPI="EkronCCG.lpi"

# Detect system
detect_system() {
  if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID="$ID"
    OS_VERSION="$VERSION_ID"
  else
    OS_ID="unknown"
  fi
}

# Print colored message
print_msg() {
  local color=$1
  shift
  echo -e "${color}$@${NC}"
}

# Print header
print_header() {
  echo ""
  print_msg "$BLUE" "=========================================="
  print_msg "$BLUE" "$1"
  print_msg "$BLUE" "=========================================="
  echo ""
}

# Check if command exists
command_exists() {
  command -v "$1" >/dev/null 2>&1
}

# Install dependencies based on distro
install_dependencies() {
  print_header "Installing Dependencies"
  
  detect_system
  
  case "$OS_ID" in
    ubuntu|debian)
      print_msg "$GREEN" "Installing for Ubuntu/Debian..."
      sudo apt update
      sudo apt install -y \
        lazarus fpc fpc-source \
        mingw-w64 binutils-mingw-w64 gcc-mingw-w64 \
        wine winetricks \
        git make
      ;;
    
    fedora)
      print_msg "$GREEN" "Installing for Fedora..."
      sudo dnf install -y \
        lazarus fpc \
        mingw64-gcc mingw64-binutils \
        wine winetricks \
        git make
      ;;
    
    arch|manjaro)
      print_msg "$GREEN" "Installing for Arch/Manjaro..."
      sudo pacman -S --needed \
        lazarus fpc \
        mingw-w64-gcc \
        wine winetricks \
        git make
      ;;
    
    *)
      print_msg "$RED" "Unknown distro: $OS_ID"
      print_msg "$YELLOW" "Please install manually:"
      echo "  - Lazarus IDE"
      echo "  - Free Pascal Compiler (FPC)"
      echo "  - MinGW-w64 (for cross-compilation)"
      echo "  - Wine (for testing)"
      exit 1
      ;;
  esac
  
  print_msg "$GREEN" "✓ Dependencies installed"
}

# Setup DirectX headers
setup_directx() {
  print_header "Setting up DirectX Headers"
  
  JEDI_DIR="external/jedi"
  
  if [ -d "$JEDI_DIR" ]; then
    print_msg "$YELLOW" "JEDI headers already exist"
  else
    print_msg "$GREEN" "Cloning JEDI DirectX headers..."
    mkdir -p external
    git clone --depth 1 https://github.com/danielmarschall/jedi-apilib.git "$JEDI_DIR"
  fi
  
  print_msg "$GREEN" "✓ DirectX headers ready"
}

# Build for Linux (SDL2)
build_linux() {
  print_header "Building for Linux (SDL2)"
  
  if ! command_exists fpc; then
    print_msg "$RED" "FPC not found. Run: $0 deps"
    exit 1
  fi
  
  mkdir -p bin/linux lib/x86_64-linux
  
  print_msg "$GREEN" "Compiling with FPC..."
  fpc \
    -MObjFPC \
    -Scghi \
    -O3 \
    -CX \
    -XX \
    -Xs \
    -FEbin/linux \
    -FUlib/x86_64-linux \
    -Fusrc \
    "$PROJECT_FILE"
  
  print_msg "$GREEN" "✓ Build complete: bin/linux/$PROJECT_NAME"
}

# Cross-compile for Windows
build_windows() {
  print_header "Cross-compiling for Windows (DirectX 10)"
  
  if ! command_exists x86_64-w64-mingw32-gcc; then
    print_msg "$RED" "MinGW-w64 not found. Run: $0 deps"
    exit 1
  fi
  
  setup_directx
  
  mkdir -p bin/win64 lib/x86_64-win64
  
  print_msg "$GREEN" "Cross-compiling with FPC..."
  fpc \
    -Twin64 \
    -Px86_64 \
    -MObjFPC \
    -Scghi \
    -O3 \
    -CX \
    -XX \
    -Xs \
    -WG \
    -FEbin/win64 \
    -FUlib/x86_64-win64 \
    -Fusrc \
    -Fiexternal/jedi/DirectX \
    "$PROJECT_FILE"
  
  print_msg "$GREEN" "✓ Build complete: bin/win64/$PROJECT_NAME.exe"
}

# Build with Lazarus
build_lazarus() {
  print_header "Building with Lazarus"
  
  local mode=$1
  
  if ! command_exists lazbuild; then
    print_msg "$RED" "lazbuild not found. Install Lazarus first."
    exit 1
  fi
  
  case "$mode" in
    linux)
      BUILD_MODE="Linux-SDL2"
      ;;
    windows)
      BUILD_MODE="Windows-DX10-CrossCompile"
      setup_directx
      ;;
    *)
      BUILD_MODE="Linux-SDL2"
      ;;
  esac
  
  print_msg "$GREEN" "Building with mode: $BUILD_MODE"
  
  lazbuild \
    --build-mode="$BUILD_MODE" \
    --build-all \
    "$PROJECT_LPI"
  
  print_msg "$GREEN" "✓ Lazarus build complete"
}

# Setup Wine prefix for testing
setup_wine() {
  print_header "Setting up Wine Environment"
  
  export WINEPREFIX="$HOME/.wine-ekron-test"
  export WINEARCH=win64
  
  if [ ! -d "$WINEPREFIX" ]; then
    print_msg "$GREEN" "Creating Wine prefix..."
    wineboot -u
    
    print_msg "$GREEN" "Installing DXVK..."
    winetricks -q dxvk
    
    print_msg "$GREEN" "Installing DirectX runtime..."
    winetricks -q d3dx9 d3dx10
    
    print_msg "$GREEN" "Installing Visual C++ runtime..."
    winetricks -q vcrun2019
  else
    print_msg "$YELLOW" "Wine prefix already exists"
  fi
  
  print_msg "$GREEN" "✓ Wine environment ready"
}

# Test with Wine
test_wine() {
  print_header "Testing with Wine"
  
  EXE_PATH="bin/win64/$PROJECT_NAME.exe"
  
  if [ ! -f "$EXE_PATH" ]; then
    print_msg "$RED" "Windows executable not found. Build first: $0 build-win"
    exit 1
  fi
  
  setup_wine
  
  export WINEPREFIX="$HOME/.wine-ekron-test"
  export WINEARCH=win64
  export DXVK_HUD=fps,memory,version
  
  print_msg "$GREEN" "Launching with Wine..."
  cd "$(dirname "$EXE_PATH")"
  wine "$(basename "$EXE_PATH")"
}

# Package for distribution
package_game() {
  print_header "Packaging Game"
  
  local platform=$1
  RELEASE_DIR="release/$PROJECT_NAME"
  
  case "$platform" in
    linux)
      print_msg "$GREEN" "Packaging Linux version..."
      mkdir -p "$RELEASE_DIR"
      cp bin/linux/$PROJECT_NAME "$RELEASE_DIR/"
      cp -r shaders assets "$RELEASE_DIR/" 2>/dev/null || true
      
      # Create launcher script
      cat > "$RELEASE_DIR/launch.sh" << 'EOF'
#!/bin/bash
cd "$(dirname "$0")"
./EkronCCG "$@"
EOF
      chmod +x "$RELEASE_DIR/launch.sh"
      chmod +x "$RELEASE_DIR/$PROJECT_NAME"
      
      tar -czf "release/$PROJECT_NAME-Linux-x64.tar.gz" -C release "$PROJECT_NAME"
      print_msg "$GREEN" "✓ Linux package: release/$PROJECT_NAME-Linux-x64.tar.gz"
      ;;
    
    windows)
      print_msg "$GREEN" "Packaging Windows version..."
      mkdir -p "$RELEASE_DIR"
      cp bin/win64/$PROJECT_NAME.exe "$RELEASE_DIR/"
      cp -r shaders assets "$RELEASE_DIR/" 2>/dev/null || true
      
      # Copy required DLLs
      if [ -n "$WINEPREFIX" ] && [ -d "$WINEPREFIX" ]; then
        cp "$WINEPREFIX/drive_c/windows/system32/d3dx10_43.dll" "$RELEASE_DIR/" 2>/dev/null || true
      fi
      
      cd release
      zip -r "$PROJECT_NAME-Windows-DX10.zip" "$PROJECT_NAME"
      cd ..
      print_msg "$GREEN" "✓ Windows package: release/$PROJECT_NAME-Windows-DX10.zip"
      ;;
    
    *)
      print_msg "$RED" "Unknown platform: $platform"
      echo "Usage: $0 package [linux|windows]"
      exit 1
      ;;
  esac
}

# Create Proton-compatible structure
package_proton() {
  print_header "Creating Proton-Compatible Package"
  
  PROTON_DIR="release/${PROJECT_NAME}-Proton"
  
  mkdir -p "$PROTON_DIR"
  
  # Copy Windows build
  cp bin/win64/$PROJECT_NAME.exe "$PROTON_DIR/"
  cp -r shaders assets "$PROTON_DIR/" 2>/dev/null || true
  
  # Create Steam-compatible launcher
  cat > "$PROTON_DIR/launch_proton.sh" << 'EOF'
#!/bin/bash
# Ekron CCG Proton Launcher

PROTON_PATH="$HOME/.steam/steam/steamapps/common/Proton - Experimental"
GAME_DIR="$(dirname "$(readlink -f "$0")")"

export STEAM_COMPAT_DATA_PATH="$HOME/.proton-ekron"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$HOME/.steam/steam"

cd "$GAME_DIR"
"$PROTON_PATH/proton" run EkronCCG.exe "$@"
EOF
  chmod +x "$PROTON_DIR/launch_proton.sh"
  
  # Create README
  cat > "$PROTON_DIR/README.txt" << 'EOF'
Ekron CCG - Steam Proton Edition

INSTALLATION:
1. Install Steam with Proton support
2. Extract this folder to: ~/Games/EkronCCG/
3. In Steam:
   - Games → Add a Non-Steam Game
   - Browse to: ~/Games/EkronCCG/EkronCCG.exe
   - Right-click game → Properties → Compatibility
   - Check "Force the use of a specific Steam Play compatibility tool"
   - Select "Proton Experimental" or "Proton 8.0+"
4. Launch from Steam

MANUAL LAUNCH:
./launch_proton.sh

REQUIREMENTS:
- Steam with Proton
- Vulkan drivers
- 256MB VRAM minimum

For issues, see: https://github.com/ringsce/ekron_ccg
EOF
  
  cd release
  tar -czf "${PROJECT_NAME}-Proton.tar.gz" "${PROJECT_NAME}-Proton"
  cd ..
  
  print_msg "$GREEN" "✓ Proton package: release/$PROJECT_NAME-Proton.tar.gz"
}

# Clean build artifacts
clean() {
  print_header "Cleaning Build Artifacts"
  
  rm -rf bin lib release
  rm -f *.o *.ppu *.compiled
  
  print_msg "$GREEN" "✓ Clean complete"
}

# Show help
show_help() {
  cat << EOF
Ekron CCG Build System

Usage: $0 [command]

Commands:
  deps              Install dependencies for your Linux distro
  setup-dx          Download DirectX headers (JEDI)
  
  build-linux       Build native Linux version (SDL2)
  build-win         Cross-compile Windows version (DirectX 10)
  build-laz-linux   Build with Lazarus (Linux target)
  build-laz-win     Build with Lazarus (Windows cross-compile)
  
  setup-wine        Setup Wine testing environment
  test-wine         Test Windows build with Wine
  
  package-linux     Package Linux release
  package-win       Package Windows release
  package-proton    Create Proton-compatible package
  
  clean             Remove build artifacts
  help              Show this help message

Examples:
  # First time setup
  $0 deps
  
  # Build for Linux
  $0 build-linux
  ./bin/linux/$PROJECT_NAME
  
  # Cross-compile for Windows and test
  $0 build-win
  $0 test-wine
  
  # Build both and package
  $0 build-linux
  $0 build-win
  $0 package-linux
  $0 package-win
  $0 package-proton

Environment Variables:
  WINEPREFIX        Wine prefix location (default: ~/.wine-ekron-test)
  FPC_OPTS          Additional FPC options
  LAZARUS_DIR       Lazarus installation path

For more information: https://github.com/ringsce/ekron_ccg
EOF
}

# Main script
main() {
  local command=$1
  
  case "$command" in
    deps)
      install_dependencies
      ;;
    
    setup-dx)
      setup_directx
      ;;
    
    build-linux)
      build_linux
      ;;
    
    build-win)
      build_windows
      ;;
    
    build-laz-linux)
      build_lazarus linux
      ;;
    
    build-laz-win)
      build_lazarus windows
      ;;
    
    setup-wine)
      setup_wine
      ;;
    
    test-wine)
      test_wine
      ;;
    
    package-linux)
      package_game linux
      ;;
    
    package-win)
      package_game windows
      ;;
    
    package-proton)
      package_proton
      ;;
    
    clean)
      clean
      ;;
    
    help|--help|-h|"")
      show_help
      ;;
    
    *)
      print_msg "$RED" "Unknown command: $command"
      echo ""
      show_help
      exit 1
      ;;
  esac
}

# Run main with all arguments
main "$@"
