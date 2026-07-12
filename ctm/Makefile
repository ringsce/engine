# ============================================================
# CTM Interpreter (kaytec) — Cross-platform Makefile
# ============================================================
#
# Targets
# -------
#   make                      native build (auto-detected)
#   make linux-amd64          Linux  x86_64
#   make linux-arm64          Linux  aarch64 (requires cross-compiler)
#   make macos-amd64          macOS  x86_64  (Intel)
#   make macos-arm64          macOS  aarch64 (Apple Silicon)
#   make macos-universal      macOS  Universal Binary via lipo
#   make windows-amd64        Windows 7+ x86_64 .exe  (cross via MSYS2/mingw)
#   make windows-arm64        Windows 11 ARM64 .exe   (cross via MSYS2/mingw)
#   make windows-proton       Wine/Proton-compatible .exe (stripped, no debug)
#   make all-platforms        Linux + macOS 4 targets
#   make all-platforms-win    Linux + macOS + Windows targets
#   make dist                 all-platforms + .tar.gz + .zip + SHA-256
#   make editor               standalone ctmeditor (native)
#   make editor-all           ctmeditor for all platforms
#   make buildxprj            buildxprj tool (native)
#   make buildxprj-all        buildxprj for all platforms + Windows
#   make clean                remove build artefacts
#   make clean-all            remove build + dist
#   make info                 show environment + target summary
#
# Requirements — Windows cross-compilation
# -----------------------------------------
# From Linux (recommended):
#   sudo apt install fpc fpc-source \
#        gcc-mingw-w64-x86-64 binutils-mingw-w64-x86-64 \
#        zip
#
#   FPC Windows cross-compiler RTL units (from FPC source or package):
#   The package fpc-source contains the Windows units.
#   Alternatively, download the Windows FPC zip and copy the .ppu/.a files:
#     /usr/lib/fpc/<version>/units/x86_64-win64/
#
# From MSYS2 (native Windows build):
#   pacman -S mingw-w64-x86_64-fpc
#   Then run:  make windows-amd64  (from MSYS2 MinGW64 shell)
#
# Wine/Proton target:
#   The windows-proton target builds a stripped release .exe optimised
#   for Wine/Proton on Linux/Steam Deck. No debug info, no console
#   subsystem dependency — uses the GUI subsystem so Wine doesn't
#   open a terminal emulator.
#   Test with: wine dist/kaytec-windows-proton.exe --version
#
# Requirements — macOS + Linux (unchanged):
#   sudo apt install fpc fpc-source \
#        gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu
#   brew install fpc   (macOS)
# ============================================================

PROJECT      = kaytec
MAIN         = ctminterpreter.lpr
EDITOR_MAIN  = ctmeditor.lpr
EDITOR_BIN   = kaytec-editor
BXPRJ_MAIN   = buildxprj.lpr
BXPRJ_BIN    = buildxprj
FPC          = fpc
BUILD_DIR    = build
DIST_DIR     = dist
UNIT_PATH    = -Fu.
BASE         = -O2 -g -gl -vewn $(UNIT_PATH) -FU$(BUILD_DIR)

LINUX_AMD64_FLAGS = $(BASE) -Tlinux   -Px86_64  -o$(DIST_DIR)/$(PROJECT)-linux-amd64
LINUX_ARM64_FLAGS = $(BASE) -Tlinux   -Paarch64 -XPaarch64-linux-gnu- -o$(DIST_DIR)/$(PROJECT)-linux-arm64
MACOS_AMD64_FLAGS = $(BASE) -Tdarwin  -Px86_64  -o$(DIST_DIR)/$(PROJECT)-macos-amd64
MACOS_ARM64_FLAGS = $(BASE) -Tdarwin  -Paarch64 -o$(DIST_DIR)/$(PROJECT)-macos-arm64

# ============================================================
# Windows flags
# ============================================================
# -Twin64       target Windows 64-bit (Win32 API, works on Win 7+)
# -Px86_64      x86_64 CPU
# -WC           console subsystem (shows a terminal window on Windows)
# -CX           smart-link (remove unused code — smaller .exe)
# -XX           link external (use system linker / mingw ld)
# -XPi686-w64-mingw32-   cross-linker prefix for 32-bit (if needed)
# -XPx86_64-w64-mingw32- cross-linker prefix for 64-bit

WIN_CROSS_PREFIX = x86_64-w64-mingw32-

WIN_AMD64_FLAGS  = $(BASE) \
	-Twin64 -Px86_64     \
	-WC -CX -XX          \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(PROJECT)-windows-amd64.exe

# Windows ARM64 — requires FPC arm64/win64 cross RTL units
# Available in FPC trunk / 3.3.x; for 3.2.2 use the amd64 build
# and let Wine/Proton translate via x86_64
WIN_ARM64_FLAGS  = $(BASE) \
	-Twin64 -Paarch64    \
	-WC -CX -XX          \
	-o$(DIST_DIR)/$(PROJECT)-windows-arm64.exe

# Proton / Wine target — stripped release build, no debug info
# -O3           max optimise
# -Xs           strip debug symbols from binary
# -WG           GUI subsystem (Wine won't spawn a wineconsole)
# -CX -XX       smart-link + external linker
WIN_PROTON_FLAGS = -O3 $(UNIT_PATH) -FU$(BUILD_DIR) \
	-Twin64 -Px86_64     \
	-WG -Xs -CX -XX      \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(PROJECT)-windows-proton.exe

# Editor Windows variants
EDITOR_WIN_AMD64 = $(BASE) \
	-Twin64 -Px86_64 -WC -CX -XX \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(EDITOR_BIN)-windows-amd64.exe

EDITOR_WIN_PROTON = -O3 $(UNIT_PATH) -FU$(BUILD_DIR) \
	-Twin64 -Px86_64 -WG -Xs -CX -XX \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(EDITOR_BIN)-windows-proton.exe

EDITOR_LINUX_AMD64 = $(BASE) -Tlinux   -Px86_64  -o$(DIST_DIR)/$(EDITOR_BIN)-linux-amd64
EDITOR_LINUX_ARM64 = $(BASE) -Tlinux   -Paarch64 -XPaarch64-linux-gnu- -o$(DIST_DIR)/$(EDITOR_BIN)-linux-arm64
EDITOR_MACOS_AMD64 = $(BASE) -Tdarwin  -Px86_64  -o$(DIST_DIR)/$(EDITOR_BIN)-macos-amd64
EDITOR_MACOS_ARM64 = $(BASE) -Tdarwin  -Paarch64 -o$(DIST_DIR)/$(EDITOR_BIN)-macos-arm64

# ============================================================
# buildxprj — project build tool flags
# buildxprj is self-contained; it only needs SysUtils/Classes/Process.
# No extra unit path beyond -Fu. is required.
# ============================================================
BXPRJ_LINUX_AMD64  = $(BASE) -Tlinux   -Px86_64  -o$(DIST_DIR)/$(BXPRJ_BIN)-linux-amd64
BXPRJ_LINUX_ARM64  = $(BASE) -Tlinux   -Paarch64 -XPaarch64-linux-gnu- -o$(DIST_DIR)/$(BXPRJ_BIN)-linux-arm64
BXPRJ_MACOS_AMD64  = $(BASE) -Tdarwin  -Px86_64  -o$(DIST_DIR)/$(BXPRJ_BIN)-macos-amd64
BXPRJ_MACOS_ARM64  = $(BASE) -Tdarwin  -Paarch64 -o$(DIST_DIR)/$(BXPRJ_BIN)-macos-arm64

BXPRJ_WIN_AMD64    = $(BASE) \
	-Twin64 -Px86_64 -WC -CX -XX \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(BXPRJ_BIN)-windows-amd64.exe

BXPRJ_WIN_PROTON   = -O3 $(UNIT_PATH) -FU$(BUILD_DIR) \
	-Twin64 -Px86_64 -WG -Xs -CX -XX \
	-XP$(WIN_CROSS_PREFIX) \
	-o$(DIST_DIR)/$(BXPRJ_BIN)-windows-proton.exe

# ============================================================
# kaytehost — kayte built-ins exported as a shared library.
# FPC writes exactly the name passed to -o, so the platform
# extension (.so / .dylib / .dll) is given explicitly here.
# ============================================================
KAYTEHOST_MAIN = kaytehost.lpr

KAYTEHOST_LINUX_AMD64 = $(BASE) -Tlinux  -Px86_64  -o$(DIST_DIR)/libkaytehost-linux-amd64.so
KAYTEHOST_LINUX_ARM64 = $(BASE) -Tlinux  -Paarch64 -XPaarch64-linux-gnu- -o$(DIST_DIR)/libkaytehost-linux-arm64.so
KAYTEHOST_MACOS_AMD64 = $(BASE) -Tdarwin -Px86_64  -o$(DIST_DIR)/libkaytehost-macos-amd64.dylib
KAYTEHOST_MACOS_ARM64 = $(BASE) -Tdarwin -Paarch64 -o$(DIST_DIR)/libkaytehost-macos-arm64.dylib
KAYTEHOST_WIN_AMD64   = $(BASE) -Twin64 -Px86_64 -CX -XX -XP$(WIN_CROSS_PREFIX) -o$(DIST_DIR)/kaytehost-windows-amd64.dll

UNAME_S := $(shell uname -s 2>/dev/null || echo Unknown)
UNAME_M := $(shell uname -m 2>/dev/null || echo Unknown)
NATIVE_FLAGS = $(BASE) -o$(PROJECT)

DIST_BINS = $(PROJECT)-linux-amd64 $(PROJECT)-linux-arm64 \
            $(PROJECT)-macos-amd64 $(PROJECT)-macos-arm64 \
            $(BXPRJ_BIN)-linux-amd64 $(BXPRJ_BIN)-linux-arm64 \
            $(BXPRJ_BIN)-macos-amd64 $(BXPRJ_BIN)-macos-arm64

DIST_BINS_WIN = $(PROJECT)-windows-amd64.exe \
                $(PROJECT)-windows-proton.exe  \
                $(BXPRJ_BIN)-windows-amd64.exe \
                $(BXPRJ_BIN)-windows-proton.exe

.PHONY: all native linux-amd64 linux-arm64 macos-amd64 macos-arm64 \
        macos-universal all-platforms                               \
        windows-amd64 windows-arm64 windows-proton all-platforms-win \
        dist editor editor-all                                      \
        buildxprj buildxprj-all                                     \
        kaytehost kaytehost-all                                      \
        clean clean-all info

all: native

native: $(BUILD_DIR)
	@echo ">>> $(PROJECT) native ($(UNAME_S)/$(UNAME_M)) ..."
	$(FPC) $(NATIVE_FLAGS) $(MAIN)
	@echo ">>> Done: ./$(PROJECT)"
	@echo ">>> $(BXPRJ_BIN) native ..."
	$(FPC) $(BASE) -o$(BXPRJ_BIN) $(BXPRJ_MAIN)
	@echo ">>> Done: ./$(BXPRJ_BIN)"

linux-amd64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Linux x86_64 — kaytec ..."
	$(FPC) $(LINUX_AMD64_FLAGS) $(MAIN)
	@chmod +x $(DIST_DIR)/$(PROJECT)-linux-amd64
	@file     $(DIST_DIR)/$(PROJECT)-linux-amd64
	@echo ">>> Linux x86_64 — buildxprj ..."
	$(FPC) $(BXPRJ_LINUX_AMD64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-linux-amd64
	@ls -lh   $(DIST_DIR)/$(PROJECT)-linux-amd64 $(DIST_DIR)/$(BXPRJ_BIN)-linux-amd64

linux-arm64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Linux aarch64 (cross) — kaytec ..."
	@which aarch64-linux-gnu-ld >/dev/null 2>&1 || \
	  { echo "ERROR: aarch64 cross-linker not found."; \
	    echo "  sudo apt install gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu"; \
	    exit 1; }
	$(FPC) $(LINUX_ARM64_FLAGS) $(MAIN)
	@chmod +x $(DIST_DIR)/$(PROJECT)-linux-arm64
	@echo ">>> Linux aarch64 (cross) — buildxprj ..."
	$(FPC) $(BXPRJ_LINUX_ARM64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-linux-arm64
	@ls -lh   $(DIST_DIR)/$(PROJECT)-linux-arm64 $(DIST_DIR)/$(BXPRJ_BIN)-linux-arm64

macos-amd64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> macOS x86_64 (Intel) — kaytec ..."
	$(FPC) $(MACOS_AMD64_FLAGS) $(MAIN)
	@chmod +x $(DIST_DIR)/$(PROJECT)-macos-amd64
	@echo ">>> macOS x86_64 (Intel) — buildxprj ..."
	$(FPC) $(BXPRJ_MACOS_AMD64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-macos-amd64
	@ls -lh   $(DIST_DIR)/$(PROJECT)-macos-amd64 $(DIST_DIR)/$(BXPRJ_BIN)-macos-amd64

macos-arm64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> macOS aarch64 (Apple Silicon) — kaytec ..."
	$(FPC) $(MACOS_ARM64_FLAGS) $(MAIN)
	@chmod +x $(DIST_DIR)/$(PROJECT)-macos-arm64
	@echo ">>> macOS aarch64 (Apple Silicon) — buildxprj ..."
	$(FPC) $(BXPRJ_MACOS_ARM64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-macos-arm64
	@ls -lh   $(DIST_DIR)/$(PROJECT)-macos-arm64 $(DIST_DIR)/$(BXPRJ_BIN)-macos-arm64

macos-universal: macos-amd64 macos-arm64
	@echo ">>> macOS Universal (lipo) ..."
	@which lipo >/dev/null 2>&1 || { echo "ERROR: lipo requires macOS."; exit 1; }
	lipo -create \
	     $(DIST_DIR)/$(PROJECT)-macos-amd64 \
	     $(DIST_DIR)/$(PROJECT)-macos-arm64 \
	     -output $(DIST_DIR)/$(PROJECT)-macos-universal
	@chmod +x $(DIST_DIR)/$(PROJECT)-macos-universal
	@lipo -info $(DIST_DIR)/$(PROJECT)-macos-universal
	@ls -lh     $(DIST_DIR)/$(PROJECT)-macos-universal

# ============================================================
# Windows — cross-compile from Linux using mingw-w64 + FPC Win64 RTL
# ============================================================
windows-amd64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Windows x86_64 (Win7+, console) — kaytec ..."
	@which $(WIN_CROSS_PREFIX)ld >/dev/null 2>&1 || \
	  { echo "ERROR: mingw-w64 cross-linker not found."; \
	    echo "  Debian/Ubuntu: sudo apt install gcc-mingw-w64-x86-64 binutils-mingw-w64-x86-64"; \
	    echo "  MSYS2 (native): pacman -S mingw-w64-x86_64-gcc"; \
	    exit 1; }
	$(FPC) $(WIN_AMD64_FLAGS) $(MAIN)
	@ls -lh $(DIST_DIR)/$(PROJECT)-windows-amd64.exe
	@echo ">>> Windows x86_64 — buildxprj ..."
	$(FPC) $(BXPRJ_WIN_AMD64) $(BXPRJ_MAIN)
	@ls -lh $(DIST_DIR)/$(BXPRJ_BIN)-windows-amd64.exe

windows-arm64: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Windows ARM64 (Win11 ARM, requires FPC arm64/win64 RTL units) ..."
	@echo "    NOTE: FPC 3.2.2 does not ship Win/ARM64 RTL — use FPC trunk or"
	@echo "          run the amd64 .exe under Windows on ARM via x64 emulation."
	$(FPC) $(WIN_ARM64_FLAGS) $(MAIN)
	@ls -lh $(DIST_DIR)/$(PROJECT)-windows-arm64.exe
	@file   $(DIST_DIR)/$(PROJECT)-windows-arm64.exe

windows-proton: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Windows x86_64 — Wine/Proton — kaytec ..."
	@which $(WIN_CROSS_PREFIX)ld >/dev/null 2>&1 || \
	  { echo "ERROR: mingw-w64 cross-linker not found."; \
	    echo "  sudo apt install gcc-mingw-w64-x86-64 binutils-mingw-w64-x86-64"; \
	    exit 1; }
	$(FPC) $(WIN_PROTON_FLAGS) $(MAIN)
	@ls -lh $(DIST_DIR)/$(PROJECT)-windows-proton.exe
	@echo ">>> Windows x86_64 — Wine/Proton — buildxprj ..."
	$(FPC) $(BXPRJ_WIN_PROTON) $(BXPRJ_MAIN)
	@ls -lh $(DIST_DIR)/$(BXPRJ_BIN)-windows-proton.exe
	@echo "    Test: wine $(DIST_DIR)/$(PROJECT)-windows-proton.exe"
	@echo "    Test: wine $(DIST_DIR)/$(BXPRJ_BIN)-windows-proton.exe"

# ============================================================
# buildxprj — standalone targets
# ============================================================
buildxprj: $(BUILD_DIR)
	@echo ">>> buildxprj native ($(UNAME_S)/$(UNAME_M)) ..."
	$(FPC) $(BASE) -o$(BXPRJ_BIN) $(BXPRJ_MAIN)
	@echo ">>> Done: ./$(BXPRJ_BIN)"

buildxprj-all: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> buildxprj — Linux amd64 ..."
	$(FPC) $(BXPRJ_LINUX_AMD64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-linux-amd64
	@echo ">>> buildxprj — Linux arm64 ..."
	$(FPC) $(BXPRJ_LINUX_ARM64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-linux-arm64
	@echo ">>> buildxprj — macOS amd64 ..."
	$(FPC) $(BXPRJ_MACOS_AMD64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-macos-amd64
	@echo ">>> buildxprj — macOS arm64 ..."
	$(FPC) $(BXPRJ_MACOS_ARM64) $(BXPRJ_MAIN)
	@chmod +x $(DIST_DIR)/$(BXPRJ_BIN)-macos-arm64
	@echo ">>> buildxprj — Windows amd64 ..."
	$(FPC) $(BXPRJ_WIN_AMD64) $(BXPRJ_MAIN)
	@echo ">>> buildxprj — Windows Proton ..."
	$(FPC) $(BXPRJ_WIN_PROTON) $(BXPRJ_MAIN)
	@echo ""
	@ls -lh $(DIST_DIR)/$(BXPRJ_BIN)-* 2>/dev/null

# ============================================================
# kaytehost — standalone targets
# ============================================================
kaytehost: $(BUILD_DIR)
	@echo ">>> kaytehost (native shared library, $(UNAME_S)/$(UNAME_M)) ..."
ifeq ($(UNAME_S),Darwin)
	$(FPC) $(BASE) -olibkaytehost.dylib $(KAYTEHOST_MAIN)
	@echo ">>> Done: ./libkaytehost.dylib"
else
	$(FPC) $(BASE) -olibkaytehost.so $(KAYTEHOST_MAIN)
	@echo ">>> Done: ./libkaytehost.so"
endif

kaytehost-all: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> kaytehost — Linux amd64 ..."
	$(FPC) $(KAYTEHOST_LINUX_AMD64) $(KAYTEHOST_MAIN)
	@echo ">>> kaytehost — Linux arm64 ..."
	$(FPC) $(KAYTEHOST_LINUX_ARM64) $(KAYTEHOST_MAIN)
	@echo ">>> kaytehost — macOS amd64 ..."
	$(FPC) $(KAYTEHOST_MACOS_AMD64) $(KAYTEHOST_MAIN)
	@echo ">>> kaytehost — macOS arm64 ..."
	$(FPC) $(KAYTEHOST_MACOS_ARM64) $(KAYTEHOST_MAIN)
	@echo ">>> kaytehost — Windows amd64 ..."
	$(FPC) $(KAYTEHOST_WIN_AMD64) $(KAYTEHOST_MAIN)
	@ls -lh $(DIST_DIR)/kaytehost-* 2>/dev/null

# All Linux + macOS + Windows
all-platforms-win: linux-amd64 linux-arm64 macos-amd64 macos-arm64 \
                   windows-amd64 windows-proton
	@echo ""
	@echo ">>> All platforms (including Windows) built:"
	@ls -lh $(DIST_DIR)/$(PROJECT)-* 2>/dev/null

editor: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Editor (native) ..."
	$(FPC) $(BASE) -o$(EDITOR_BIN) $(EDITOR_MAIN)
	@echo ">>> Done: ./$(EDITOR_BIN)"

editor-all: $(BUILD_DIR) $(DIST_DIR)
	@echo ">>> Editor — Linux amd64 ..."
	$(FPC) $(EDITOR_LINUX_AMD64) $(EDITOR_MAIN)
	@echo ">>> Editor — Linux arm64 ..."
	$(FPC) $(EDITOR_LINUX_ARM64) $(EDITOR_MAIN)
	@echo ">>> Editor — macOS amd64 ..."
	$(FPC) $(EDITOR_MACOS_AMD64) $(EDITOR_MAIN)
	@echo ">>> Editor — macOS arm64 ..."
	$(FPC) $(EDITOR_MACOS_ARM64) $(EDITOR_MAIN)
	@echo ">>> Editor — Windows amd64 ..."
	$(FPC) $(EDITOR_WIN_AMD64) $(EDITOR_MAIN)
	@echo ">>> Editor — Windows Proton ..."
	$(FPC) $(EDITOR_WIN_PROTON) $(EDITOR_MAIN)
	@ls -lh $(DIST_DIR)/$(EDITOR_BIN)-* 2>/dev/null

all-platforms: linux-amd64 linux-arm64 macos-amd64 macos-arm64
	@echo ">>> All platforms (Linux + macOS) built:"
	@ls -lh $(DIST_DIR)/$(PROJECT)-* 2>/dev/null

dist: all-platforms-win
	@echo ">>> Compressing Linux + macOS ..."
	@cd $(DIST_DIR) && for BIN in $(DIST_BINS); do \
	  [ -f "$$BIN" ] && tar czf "$$BIN.tar.gz" "$$BIN" && echo "    $$BIN.tar.gz"; \
	done
	@echo ">>> Compressing Windows (.zip) ..."
	@cd $(DIST_DIR) && for BIN in $(DIST_BINS_WIN); do \
	  [ -f "$$BIN" ] && zip -q "$$BIN.zip" "$$BIN" && echo "    $$BIN.zip"; \
	done
	@echo ">>> SHA-256 checksums:"
	@cd $(DIST_DIR) && \
	  { sha256sum $(PROJECT)-*.tar.gz $(PROJECT)-*.zip 2>/dev/null || \
	    shasum -a 256 $(PROJECT)-*.tar.gz $(PROJECT)-*.zip; } | tee SHA256SUMS.txt
	@echo ">>> Distribution ready in $(DIST_DIR)/"
	@ls -lh $(DIST_DIR)/

$(BUILD_DIR):
	@mkdir -p $(BUILD_DIR)

$(DIST_DIR):
	@mkdir -p $(DIST_DIR)

clean:
	@rm -f  $(PROJECT) $(EDITOR_BIN) $(BXPRJ_BIN)
	@rm -f  kaytehost kaytehost.so kaytehost.dll libkaytehost.so libkaytehost.dylib
	@rm -rf $(BUILD_DIR)
	@rm -f  *.o *.ppu link.res ppas.sh ppas.bat
	@echo ">>> Cleaned."

clean-all: clean
	@rm -rf $(DIST_DIR)
	@echo ">>> Cleaned dist/."

info:
	@echo "=============================================="
	@echo "  CTM Interpreter — kaytec"
	@echo "=============================================="
	@echo "  Host OS    : $(UNAME_S)"
	@echo "  Host arch  : $(UNAME_M)"
	@echo "  FPC        : $$($(FPC) -iV 2>/dev/null || echo not found)"
	@echo "  FPC OS     : $$($(FPC) -iTO 2>/dev/null || echo ?)"
	@echo "  FPC CPU    : $$($(FPC) -iTP 2>/dev/null || echo ?)"
	@echo ""
	@echo "  make                     native"
	@echo "  make linux-amd64         Linux x86_64"
	@echo "  make linux-arm64         Linux aarch64 (cross)"
	@echo "  make macos-amd64         macOS Intel"
	@echo "  make macos-arm64         macOS Apple Silicon"
	@echo "  make macos-universal     macOS fat binary"
	@echo "  make windows-amd64       Windows 7+ x86_64 .exe (console)"
	@echo "  make windows-arm64       Windows ARM64 .exe (FPC trunk)"
	@echo "  make windows-proton      Wine/Proton .exe (stripped, no debug)"
	@echo "  make all-platforms       Linux + macOS (4 targets)"
	@echo "  make all-platforms-win   Linux + macOS + Windows"
	@echo "  make dist                all + archives + SHA256"
	@echo "  make editor              editor native"
	@echo "  make editor-all          editor all platforms + Windows"
	@echo "  make buildxprj           buildxprj tool (native)"
	@echo "  make buildxprj-all       buildxprj all platforms + Windows"
	@echo "  make kaytehost           kayte built-ins as shared library (native)"
	@echo "  make kaytehost-all       kaytehost all platforms + Windows"
	@echo "  make clean / clean-all"
	@echo ""
	@echo "  Windows cross-compile requirements (Debian/Ubuntu):"
	@echo "    sudo apt install gcc-mingw-w64-x86-64 binutils-mingw-w64-x86-64 zip"
	@echo "    FPC Win64 RTL units in /usr/lib/fpc/<ver>/units/x86_64-win64/"
	@echo "=============================================="
