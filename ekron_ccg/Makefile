# Ekron CCG - Cross-Platform Makefile
# Supports: macOS, Linux, Windows, OS/2
# Compiler: Free Pascal 3.2.2+

#==============================================================================
# Configuration
#==============================================================================

# Project name
PROJECT = ekron_ccg
VERSION = 1.0.0

# Compiler
FPC = fpc
FPCVERSION = 3.2.2

# Directories
SRC_DIR = src
BUILD_DIR = build
BIN_DIR = bin
OBJ_DIR = obj
LIB_DIR = lib

# Source files
UNITS = EkronGLContext.pas \
        EkronShader.pas \
        EkronTexture.pas \
        EkronRenderer.pas

# Auto-detect main source file location (try multiple places)
MAIN_SOURCE := $(firstword \
	$(wildcard examples/EkronGLExample.pas) \
	$(wildcard EkronGLExample.pas) \
	$(wildcard examples/*.pas) \
	$(wildcard *Example.pas))

# If no source found, use default path
ifeq ($(MAIN_SOURCE),)
    MAIN_SOURCE = examples/EkronGLExample.pas
    MAIN_SOURCE_MISSING = 1
endif

#==============================================================================
# Platform Detection
#==============================================================================

# Detect host OS
UNAME_S := $(shell uname -s 2>/dev/null || echo Windows)
UNAME_M := $(shell uname -m 2>/dev/null || echo x86_64)

ifeq ($(UNAME_S),Darwin)
    HOST_OS = macos
    HOST_ARCH = $(UNAME_M)
    EXE_EXT =
    LIB_EXT = .dylib
endif

ifeq ($(UNAME_S),Linux)
    HOST_OS = linux
    HOST_ARCH = $(UNAME_M)
    EXE_EXT =
    LIB_EXT = .so
endif

ifeq ($(findstring MINGW,$(UNAME_S)),MINGW)
    HOST_OS = windows
    HOST_ARCH = x86_64
    EXE_EXT = .exe
    LIB_EXT = .dll
endif

ifeq ($(findstring CYGWIN,$(UNAME_S)),CYGWIN)
    HOST_OS = windows
    HOST_ARCH = x86_64
    EXE_EXT = .exe
    LIB_EXT = .dll
endif

# Default target platform (same as host)
TARGET_OS ?= $(HOST_OS)
TARGET_ARCH ?= $(HOST_ARCH)

#==============================================================================
# Compiler Flags
#==============================================================================

# Common flags
FPC_COMMON = -Mobjfpc -Scghi -O1 -g -gl -viwn

# Unit search paths
FPC_UNITS = -Fu$(SRC_DIR) -Fu$(LIB_DIR)

# Output directories
FPC_OUTPUT = -FU$(OBJ_DIR)/$(TARGET_OS) \
             -FE$(BIN_DIR)/$(TARGET_OS)

# Include paths
FPC_INCLUDE = -Fi$(SRC_DIR)

#==============================================================================
# Platform-Specific Settings
#==============================================================================

# macOS (Darwin)
ifeq ($(TARGET_OS),macos)
    TARGET_DEFINE = -Tdarwin
    
    ifeq ($(TARGET_ARCH),x86_64)
        FPC_CPU = -Px86_64
        FPC_ABI =
    else ifeq ($(TARGET_ARCH),aarch64)
        FPC_CPU = -Paarch64
        FPC_ABI =
    endif
    
    FPC_OPENGL = -k"-framework OpenGL" -k"-framework Cocoa"
    OUTPUT_EXT =
    OUTPUT_NAME = $(PROJECT)
endif

# Linux
ifeq ($(TARGET_OS),linux)
    TARGET_DEFINE = -Tlinux
    
    ifeq ($(TARGET_ARCH),x86_64)
        FPC_CPU = -Px86_64
        FPC_ABI =
    else ifeq ($(TARGET_ARCH),i386)
        FPC_CPU = -Pi386
        FPC_ABI =
    else ifeq ($(TARGET_ARCH),aarch64)
        FPC_CPU = -Paarch64
        FPC_ABI =
    else ifeq ($(TARGET_ARCH),arm)
        FPC_CPU = -Parm
        FPC_ABI = -CfVFPV3
    endif
    
    FPC_OPENGL = -k"-lGL" -k"-lGLU" -k"-lX11"
    OUTPUT_EXT =
    OUTPUT_NAME = $(PROJECT)
endif

# Windows
ifeq ($(TARGET_OS),windows)
    TARGET_DEFINE = -Twin64
    
    ifeq ($(TARGET_ARCH),x86_64)
        FPC_CPU = -Px86_64
        FPC_ABI =
    else ifeq ($(TARGET_ARCH),i386)
        FPC_CPU = -Pi386
        FPC_ABI =
        TARGET_DEFINE = -Twin32
    endif
    
    FPC_OPENGL = -k"-lopengl32" -k"-lglu32"
    OUTPUT_EXT = .exe
    OUTPUT_NAME = $(PROJECT)
endif

# OS/2
ifeq ($(TARGET_OS),os2)
    TARGET_DEFINE = -Tos2
    FPC_CPU = -Pi386
    FPC_ABI =
    FPC_OPENGL =
    OUTPUT_EXT = .exe
    OUTPUT_NAME = $(PROJECT)
endif

#==============================================================================
# Build Modes
#==============================================================================

# Debug build
ifeq ($(BUILD_MODE),debug)
    FPC_FLAGS = $(FPC_COMMON) -O- -g -gl -Ci -Co -Cr -CR -Sa
    BUILD_SUFFIX = _debug
else
    # Release build (default)
    FPC_FLAGS = $(FPC_COMMON) -O3 -Xs -XX
    BUILD_SUFFIX =
endif

# Combine all flags
FPC_ALL = $(FPC_FLAGS) $(FPC_CPU) $(FPC_ABI) $(TARGET_DEFINE) \
          $(FPC_UNITS) $(FPC_OUTPUT) $(FPC_INCLUDE) $(FPC_OPENGL)

#==============================================================================
# Targets
#==============================================================================

.PHONY: all clean help info setup check \
        macos macos-x86_64 macos-arm64 \
        linux linux-x86_64 linux-i386 linux-arm64 linux-arm \
        windows windows-x86_64 windows-i386 \
        os2 \
        install uninstall test

# Default target
all: build

#------------------------------------------------------------------------------
# Build Target
#------------------------------------------------------------------------------

build: dirs
	@echo "==================================================================="
	@echo "Building Ekron CCG for $(TARGET_OS) ($(TARGET_ARCH))"
	@echo "==================================================================="
	@echo "Compiler: $(FPC) $(FPCVERSION)"
	@echo "Mode: $(if $(findstring debug,$(BUILD_MODE)),Debug,Release)"
	@echo "Source: $(MAIN_SOURCE)"
	@echo ""
	@if [ ! -f "$(MAIN_SOURCE)" ]; then \
		echo "ERROR: Source file not found: $(MAIN_SOURCE)"; \
		echo ""; \
		echo "Please run: make setup"; \
		echo "Or place your .pas files in the correct location:"; \
		echo "  - Main program: examples/EkronGLExample.pas"; \
		echo "  - Libraries: src/Ekron*.pas"; \
		echo ""; \
		echo "Current directory contents:"; \
		find . -maxdepth 2 -name "*.pas" 2>/dev/null || echo "  (no .pas files found)"; \
		exit 1; \
	fi
	$(FPC) $(FPC_ALL) $(MAIN_SOURCE)
	@echo ""
	@echo "==================================================================="
	@echo "Build complete!"
	@echo "Output: $(BIN_DIR)/$(TARGET_OS)/$(OUTPUT_NAME)$(OUTPUT_EXT)"
	@echo "==================================================================="

#------------------------------------------------------------------------------
# Platform-Specific Targets
#------------------------------------------------------------------------------

# macOS targets
macos: macos-x86_64

macos-x86_64:
	@$(MAKE) build TARGET_OS=macos TARGET_ARCH=x86_64

macos-arm64:
	@$(MAKE) build TARGET_OS=macos TARGET_ARCH=aarch64

macos-universal:
	@echo "Building universal macOS binary..."
	@$(MAKE) macos-x86_64
	@$(MAKE) macos-arm64
	@mkdir -p $(BIN_DIR)/macos-universal
	@lipo -create \
		$(BIN_DIR)/macos/$(PROJECT) \
		-output $(BIN_DIR)/macos-universal/$(PROJECT)
	@echo "Universal binary created: $(BIN_DIR)/macos-universal/$(PROJECT)"

# Linux targets
linux: linux-x86_64

linux-x86_64:
	@$(MAKE) build TARGET_OS=linux TARGET_ARCH=x86_64

linux-i386:
	@$(MAKE) build TARGET_OS=linux TARGET_ARCH=i386

linux-arm64:
	@$(MAKE) build TARGET_OS=linux TARGET_ARCH=aarch64

linux-arm:
	@$(MAKE) build TARGET_OS=linux TARGET_ARCH=arm

# Windows targets
windows: windows-x86_64

windows-x86_64:
	@$(MAKE) build TARGET_OS=windows TARGET_ARCH=x86_64

windows-i386:
	@$(MAKE) build TARGET_OS=windows TARGET_ARCH=i386

# OS/2 target
os2:
	@$(MAKE) build TARGET_OS=os2 TARGET_ARCH=i386

#------------------------------------------------------------------------------
# Build All Platforms
#------------------------------------------------------------------------------

all-platforms: macos-x86_64 macos-arm64 linux-x86_64 windows-x86_64 os2
	@echo "==================================================================="
	@echo "All platforms built successfully!"
	@echo "==================================================================="
	@echo "macOS (x86_64):   $(BIN_DIR)/macos/$(PROJECT)"
	@echo "macOS (ARM64):    $(BIN_DIR)/macos/$(PROJECT)"
	@echo "Linux (x86_64):   $(BIN_DIR)/linux/$(PROJECT)"
	@echo "Windows (x86_64): $(BIN_DIR)/windows/$(PROJECT).exe"
	@echo "OS/2 (i386):      $(BIN_DIR)/os2/$(PROJECT).exe"
	@echo "==================================================================="

#------------------------------------------------------------------------------
# Debug Builds
#------------------------------------------------------------------------------

debug:
	@$(MAKE) build BUILD_MODE=debug

macos-debug:
	@$(MAKE) macos-x86_64 BUILD_MODE=debug

linux-debug:
	@$(MAKE) linux-x86_64 BUILD_MODE=debug

windows-debug:
	@$(MAKE) windows-x86_64 BUILD_MODE=debug

os2-debug:
	@$(MAKE) os2 BUILD_MODE=debug

#------------------------------------------------------------------------------
# Setup Target
#------------------------------------------------------------------------------

setup:
	@echo "==================================================================="
	@echo "Setting up Ekron CCG project structure"
	@echo "==================================================================="
	@echo "Creating directories..."
	@mkdir -p $(SRC_DIR)
	@mkdir -p examples
	@mkdir -p $(BIN_DIR)
	@mkdir -p $(OBJ_DIR)
	@mkdir -p $(LIB_DIR)
	@mkdir -p shaders
	@mkdir -p textures
	@echo ""
	@echo "Checking for .pas files in current directory..."
	@for file in *.pas; do \
		if [ -f "$$file" ]; then \
			case $$file in \
				*Example.pas|*Main.pas|*Test.pas) \
					echo "  Moving $$file -> examples/"; \
					mv "$$file" examples/; \
					;; \
				Ekron*.pas) \
					echo "  Moving $$file -> $(SRC_DIR)/"; \
					mv "$$file" $(SRC_DIR)/; \
					;; \
				*) \
					echo "  Found: $$file (keeping in current directory)"; \
					;; \
			esac \
		fi \
	done 2>/dev/null || true
	@echo ""
	@echo "==================================================================="
	@echo "Setup complete!"
	@echo "==================================================================="
	@echo "Directory structure:"
	@echo "  $(SRC_DIR)/     - Core library units"
	@echo "  examples/  - Example programs"
	@echo "  $(BIN_DIR)/     - Compiled binaries"
	@echo "  $(OBJ_DIR)/     - Object files"
	@echo "  shaders/   - GLSL shader files"
	@echo "  textures/  - Texture assets"
	@echo ""
	@echo "Next steps:"
	@echo "  1. Place source files if not auto-moved:"
	@echo "     - Ekron*.pas files in $(SRC_DIR)/"
	@echo "     - Example program in examples/"
	@echo "  2. Run: make"
	@echo "==================================================================="

check:
	@echo "==================================================================="
	@echo "Ekron CCG Project Status"
	@echo "==================================================================="
	@echo "Detected main source: $(MAIN_SOURCE)"
	@echo "File exists: $(shell [ -f "$(MAIN_SOURCE)" ] && echo "YES" || echo "NO")"
	@echo ""
	@echo "Source files in $(SRC_DIR)/:"
	@ls -1 $(SRC_DIR)/*.pas 2>/dev/null || echo "  (none found)"
	@echo ""
	@echo "Example files in examples/:"
	@ls -1 examples/*.pas 2>/dev/null || echo "  (none found)"
	@echo ""
	@echo "Pascal files in current directory:"
	@ls -1 *.pas 2>/dev/null || echo "  (none found)"
	@echo ""
	@echo "Directory structure:"
	@echo "  $(SRC_DIR)/     $(shell [ -d "$(SRC_DIR)" ] && echo "EXISTS" || echo "MISSING - run 'make setup'")"
	@echo "  examples/  $(shell [ -d "examples" ] && echo "EXISTS" || echo "MISSING - run 'make setup'")"
	@echo "  $(BIN_DIR)/     $(shell [ -d "$(BIN_DIR)" ] && echo "EXISTS" || echo "will be created on build")"
	@echo ""
	@echo "==================================================================="
	@echo "To fix issues: make setup"
	@echo "For help: make help"
	@echo "==================================================================="

#------------------------------------------------------------------------------
# Utility Targets
#------------------------------------------------------------------------------

dirs:
	@mkdir -p $(BIN_DIR)/$(TARGET_OS)
	@mkdir -p $(OBJ_DIR)/$(TARGET_OS)
	@mkdir -p $(LIB_DIR)

clean:
	@echo "Cleaning build artifacts..."
	@rm -rf $(BIN_DIR)
	@rm -rf $(OBJ_DIR)
	@rm -f $(SRC_DIR)/*.o
	@rm -f $(SRC_DIR)/*.ppu
	@rm -f examples/*.o
	@rm -f examples/*.ppu
	@echo "Clean complete"

distclean: clean
	@echo "Removing all generated files..."
	@rm -rf $(LIB_DIR)/*.o
	@rm -rf $(LIB_DIR)/*.ppu
	@echo "Distclean complete"

#------------------------------------------------------------------------------
# Installation
#------------------------------------------------------------------------------

PREFIX ?= /usr/local
INSTALL_BIN = $(PREFIX)/bin
INSTALL_LIB = $(PREFIX)/lib
INSTALL_INCLUDE = $(PREFIX)/include/ekron

install: build
	@echo "Installing Ekron CCG to $(PREFIX)..."
	@mkdir -p $(INSTALL_BIN)
	@mkdir -p $(INSTALL_LIB)
	@mkdir -p $(INSTALL_INCLUDE)
	@cp $(BIN_DIR)/$(TARGET_OS)/$(OUTPUT_NAME)$(OUTPUT_EXT) $(INSTALL_BIN)/
	@cp $(SRC_DIR)/*.pas $(INSTALL_INCLUDE)/
	@echo "Installation complete"
	@echo "Binary installed to: $(INSTALL_BIN)/$(OUTPUT_NAME)$(OUTPUT_EXT)"

uninstall:
	@echo "Uninstalling Ekron CCG..."
	@rm -f $(INSTALL_BIN)/$(OUTPUT_NAME)$(OUTPUT_EXT)
	@rm -rf $(INSTALL_INCLUDE)
	@echo "Uninstall complete"

#------------------------------------------------------------------------------
# Testing
#------------------------------------------------------------------------------

test: build
	@echo "Running Ekron CCG..."
	@cd $(BIN_DIR)/$(TARGET_OS) && ./$(OUTPUT_NAME)$(OUTPUT_EXT)

#------------------------------------------------------------------------------
# Information
#------------------------------------------------------------------------------

info:
	@echo "==================================================================="
	@echo "Ekron CCG Build System"
	@echo "==================================================================="
	@echo "Version:          $(VERSION)"
	@echo "Compiler:         $(FPC)"
	@echo "FPC Version:      $(FPCVERSION)"
	@echo ""
	@echo "Host System:"
	@echo "  OS:             $(HOST_OS)"
	@echo "  Architecture:   $(HOST_ARCH)"
	@echo ""
	@echo "Target System:"
	@echo "  OS:             $(TARGET_OS)"
	@echo "  Architecture:   $(TARGET_ARCH)"
	@echo ""
	@echo "Directories:"
	@echo "  Source:         $(SRC_DIR)"
	@echo "  Binary:         $(BIN_DIR)/$(TARGET_OS)"
	@echo "  Objects:        $(OBJ_DIR)/$(TARGET_OS)"
	@echo ""
	@echo "Build Mode:       $(if $(findstring debug,$(BUILD_MODE)),Debug,Release)"
	@echo "==================================================================="

help:
	@echo "==================================================================="
	@echo "Ekron CCG Makefile - Available Targets"
	@echo "==================================================================="
	@echo ""
	@echo "Basic Targets:"
	@echo "  make setup        - Set up project directory structure"
	@echo "  make              - Build for current platform (release)"
	@echo "  make debug        - Build debug version for current platform"
	@echo "  make clean        - Remove build artifacts"
	@echo "  make distclean    - Remove all generated files"
	@echo "  make install      - Install to $(PREFIX)"
	@echo "  make uninstall    - Uninstall from $(PREFIX)"
	@echo "  make test         - Build and run"
	@echo ""
	@echo "Platform Targets:"
	@echo "  macOS:"
	@echo "    make macos              - Build for macOS (x86_64)"
	@echo "    make macos-x86_64       - Build for macOS (Intel)"
	@echo "    make macos-arm64        - Build for macOS (Apple Silicon)"
	@echo "    make macos-universal    - Build universal binary"
	@echo ""
	@echo "  Linux:"
	@echo "    make linux              - Build for Linux (x86_64)"
	@echo "    make linux-x86_64       - Build for Linux (64-bit)"
	@echo "    make linux-i386         - Build for Linux (32-bit)"
	@echo "    make linux-arm64        - Build for Linux (ARM 64-bit)"
	@echo "    make linux-arm          - Build for Linux (ARM 32-bit)"
	@echo ""
	@echo "  Windows:"
	@echo "    make windows            - Build for Windows (64-bit)"
	@echo "    make windows-x86_64     - Build for Windows (64-bit)"
	@echo "    make windows-i386       - Build for Windows (32-bit)"
	@echo ""
	@echo "  OS/2:"
	@echo "    make os2                - Build for OS/2"
	@echo ""
	@echo "  All Platforms:"
	@echo "    make all-platforms      - Build for all platforms"
	@echo ""
	@echo "Debug Builds:"
	@echo "    make macos-debug        - Debug build for macOS"
	@echo "    make linux-debug        - Debug build for Linux"
	@echo "    make windows-debug      - Debug build for Windows"
	@echo "    make os2-debug          - Debug build for OS/2"
	@echo ""
	@echo "Information:"
	@echo "    make info               - Show build configuration"
	@echo "    make check              - Check project file structure"
	@echo "    make help               - Show this help"
	@echo ""
	@echo "Environment Variables:"
	@echo "  TARGET_OS=<os>          - Set target OS (macos/linux/windows/os2)"
	@echo "  TARGET_ARCH=<arch>      - Set target architecture"
	@echo "  BUILD_MODE=debug        - Enable debug mode"
	@echo "  PREFIX=<path>           - Installation prefix (default: /usr/local)"
	@echo ""
	@echo "Examples:"
	@echo "  make                              # Build release for current platform"
	@echo "  make BUILD_MODE=debug             # Build debug for current platform"
	@echo "  make windows-x86_64               # Cross-compile for Windows 64-bit"
	@echo "  make TARGET_OS=linux TARGET_ARCH=arm64  # Cross-compile for Linux ARM64"
	@echo "  make all-platforms                # Build for all platforms"
	@echo "  make install PREFIX=/opt/ekron    # Install to /opt/ekron"
	@echo "==================================================================="

#------------------------------------------------------------------------------
# Version Information
#------------------------------------------------------------------------------

version:
	@echo "Ekron CCG version $(VERSION)"
	@$(FPC) -iV

#------------------------------------------------------------------------------
# Distribution Package
#------------------------------------------------------------------------------

DIST_NAME = ekron_ccg-$(VERSION)
DIST_DIR = dist

dist: all-platforms
	@echo "Creating distribution package..."
	@mkdir -p $(DIST_DIR)/$(DIST_NAME)
	@mkdir -p $(DIST_DIR)/$(DIST_NAME)/bin
	@mkdir -p $(DIST_DIR)/$(DIST_NAME)/src
	@mkdir -p $(DIST_DIR)/$(DIST_NAME)/doc
	
	@cp -r $(BIN_DIR)/* $(DIST_DIR)/$(DIST_NAME)/bin/
	@cp -r $(SRC_DIR)/*.pas $(DIST_DIR)/$(DIST_NAME)/src/
	@cp README.md $(DIST_DIR)/$(DIST_NAME)/doc/
	@cp QUICKSTART.md $(DIST_DIR)/$(DIST_NAME)/doc/
	@cp INTEGRATION.md $(DIST_DIR)/$(DIST_NAME)/doc/
	@cp Makefile $(DIST_DIR)/$(DIST_NAME)/
	
	@cd $(DIST_DIR) && tar czf $(DIST_NAME).tar.gz $(DIST_NAME)
	@cd $(DIST_DIR) && zip -r $(DIST_NAME).zip $(DIST_NAME)
	
	@echo "Distribution packages created:"
	@echo "  $(DIST_DIR)/$(DIST_NAME).tar.gz"
	@echo "  $(DIST_DIR)/$(DIST_NAME).zip"

#==============================================================================
# End of Makefile
#==============================================================================
