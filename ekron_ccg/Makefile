# Ekron CCG - top-level build wrapper
#
# This repo actually contains two independent apps (see CLAUDE.md):
#   - the desktop LCL Blackjack/Solitaire app (projects/ccg.lpr)
#   - the mobile SDL2 card game "Ekron CCG" (projects/ccg_sdl.lpr)
# plus web/ (PHP backend) and launch/ (Qt installer), neither built here.
#
# This Makefile doesn't reimplement the compiler invocations - all of that
# already lives in the shell scripts at the repo root and in the iOS Xcode
# project. It just gives short, memorable targets that call into them, since
# several of those scripts are interactive or take long argument lists.

.PHONY: help all macos sdl-macos sdl-windows sdl-windows-arm64 \
        sdl-linux-arm64 sdl-macos-sdl3 sdl-linux-arm64-sdl3 \
        sdl-windows-arm64-sdl3 sdl-all \
        ios-sim ios-sim-boot ios-sim-run ios-device \
        android clean clean-releases dry-clean

# --- Simulator device used by the ios-sim* targets ---
# Override on the command line, e.g. make ios-sim-run SIMULATOR_NAME="iPhone 16"
SIMULATOR_NAME ?= iPhone 17 Pro
IOS_SCHEME     = Ekron CCG
IOS_PROJECT    = ios/Ekron CCG/Ekron CCG.xcodeproj
IOS_BUNDLE_ID  = com.kreatyvedesigns.Ekron-CCG

help:
	@echo "Ekron CCG - build targets"
	@echo ""
	@echo "Desktop LCL app (Blackjack/Solitaire, Cocoa widgetset):"
	@echo "  make macos                    - ./build.sh -> projects/CCG.app"
	@echo ""
	@echo "Mobile SDL2 game (ccg_sdl / standalone variants), via build_windows_macos.sh:"
	@echo "  make sdl-macos                - macOS (native)"
	@echo "  make sdl-windows              - Windows x86_64"
	@echo "  make sdl-linux-arm64          - Linux ARM64 (SDL2)"
	@echo "  make sdl-windows-arm64        - Windows ARM64 (SDL2)"
	@echo "  make sdl-macos-sdl3           - macOS (SDL3 standalone)"
	@echo "  make sdl-linux-arm64-sdl3     - Linux ARM64 (SDL3)"
	@echo "  make sdl-windows-arm64-sdl3   - Windows ARM64 (SDL3)"
	@echo "  make sdl-all                  - all of the above"
	@echo ""
	@echo "iOS (mobile SDL2 game):"
	@echo "  make ios-sim                  - build for Simulator via xcodebuild"
	@echo "                                   (SIMULATOR_NAME=\"$(SIMULATOR_NAME)\")"
	@echo "  make ios-sim-run              - ios-sim, then boot/install/launch it"
	@echo "  make ios-device               - ./build_ios_macos.sh (needs a real"
	@echo "                                   CODE_SIGN_IDENTITY set in that script"
	@echo "                                   and a connected/provisioned device)"
	@echo ""
	@echo "Android (blocked - see CLAUDE.md, no prebuilt -Tandroid RTL yet):"
	@echo "  make android                  - ./build_android.sh"
	@echo ""
	@echo "Housekeeping:"
	@echo "  make clean                    - ./clean.sh (build artifacts only)"
	@echo "  make clean-releases           - ./clean.sh --releases (also drops"
	@echo "                                   projects/builds/, ~974MB)"
	@echo "  make dry-clean                - ./clean.sh --dry-run"
	@echo ""
	@echo "There is no automated test suite (see CLAUDE.md) - verifying a change"
	@echo "means actually compiling and running the relevant target above."

all: macos

# --------------------------------------------------------------------------
# Desktop LCL app
# --------------------------------------------------------------------------

macos:
	./build.sh

# --------------------------------------------------------------------------
# Mobile SDL2 game - desktop targets (menu-driven script, fed non-interactively)
# --------------------------------------------------------------------------

# sdl_menu_build.sh feeds a numbered choice into build_windows_macos.sh's
# interactive menu non-interactively (also used by the CMake ccg_sdl_* targets).
sdl-macos:
	./sdl_menu_build.sh 1

sdl-windows:
	./sdl_menu_build.sh 2

sdl-linux-arm64:
	./sdl_menu_build.sh 3

sdl-windows-arm64:
	./sdl_menu_build.sh 4

sdl-macos-sdl3:
	./sdl_menu_build.sh 5

sdl-linux-arm64-sdl3:
	./sdl_menu_build.sh 6

sdl-windows-arm64-sdl3:
	./sdl_menu_build.sh 7

sdl-all:
	./sdl_menu_build.sh 8

# --------------------------------------------------------------------------
# iOS
# --------------------------------------------------------------------------

# Simulator builds go through Xcode, not build_ios_macos.sh - the FPC/SDL2
# cross-compile runs as a Run Script build phase (BuildFPCSimulator.sh) after
# Xcode's own Sources/Frameworks/Resources phases. The simulator-ID lookup +
# xcodebuild call lives in ios_sim_build.sh (also used by the CMake
# ccg_ios_sim target) rather than duplicated inline here.
ios-sim:
	./ios_sim_build.sh "$(SIMULATOR_NAME)"

ios-sim-boot:
	@SIM_ID=$$(xcrun simctl list devices available | grep "$(SIMULATOR_NAME)" | head -1 | sed -E 's/.*\(([0-9A-F-]+)\).*/\1/'); \
	xcrun simctl boot "$$SIM_ID" 2>/dev/null || true; \
	open -a Simulator

# Build, then install and launch the freshly built .app on the booted simulator.
ios-sim-run: ios-sim ios-sim-boot
	@SIM_ID=$$(xcrun simctl list devices available | grep "$(SIMULATOR_NAME)" | head -1 | sed -E 's/.*\(([0-9A-F-]+)\).*/\1/'); \
	APP_PATH=$$(xcodebuild -project "$(IOS_PROJECT)" -scheme "$(IOS_SCHEME)" \
		-destination "platform=iOS Simulator,id=$$SIM_ID" -configuration Debug \
		-showBuildSettings 2>/dev/null | awk -F' = ' '/ BUILT_PRODUCTS_DIR =/{bp=$$2} / FULL_PRODUCT_NAME =/{fp=$$2} END{print bp"/"fp}'); \
	echo "Installing $$APP_PATH"; \
	xcrun simctl install "$$SIM_ID" "$$APP_PATH"; \
	xcrun simctl launch "$$SIM_ID" "$(IOS_BUNDLE_ID)"

# Device build - needs CODE_SIGN_IDENTITY edited in build_ios_macos.sh to a
# real, non-expired "Apple Development: ..." identity (see
# `security find-identity -p codesigning`), plus a connected/provisioned device.
ios-device:
	./build_ios_macos.sh

# --------------------------------------------------------------------------
# Android (currently blocked - see CLAUDE.md)
# --------------------------------------------------------------------------

android:
	./build_android.sh

# --------------------------------------------------------------------------
# Housekeeping
# --------------------------------------------------------------------------

clean:
	./clean.sh

clean-releases:
	./clean.sh --releases

dry-clean:
	./clean.sh --dry-run
