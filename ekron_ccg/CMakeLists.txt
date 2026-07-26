cmake_minimum_required(VERSION 3.21 FATAL_ERROR)
project(EKronCCG)
 
# ── Load custom modules ───────────────────────────────────────────────────────
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
 
include(FindSDKs)
include(FindFPC)
include(FindLazarus)
include(FindSDL2)
include(FindSDL3)
include(CrossTools)
 
# ── Project structure ─────────────────────────────────────────────────────────
# Lowercase "projects" - matches the actual directory on disk. APFS's default
# case-insensitive mode let "Projects" resolve here too, but that silently
# breaks on case-sensitive filesystems (Linux CI, case-sensitive APFS volumes).
set(PROJECTS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/projects")
set(CCG_LCL_PROJECT "${PROJECTS_DIR}/ccg.lpr")
set(CCG_SDL_PROJECT "${PROJECTS_DIR}/ccg_sdl.lpr")
 
set(EKRON_BIN "${CMAKE_CURRENT_BINARY_DIR}")
 
# =============================================================================
#  TOOL DETECTION — FPC 3.2.2+ and Lazarus (lazbuild)
#
#  The actual detection work (finding FPC_EXECUTABLE/LAZBUILD_EXECUTABLE,
#  FPC_UNIT_PATHS, and - via FindFPC.cmake - the fpcupdeluxe cross-compile
#  toolchain and its FPC_TARGETS) already happened above in the include()
#  calls. This section just enforces the minimum version and reports what
#  was found - it doesn't re-detect anything.
# =============================================================================

if(NOT FPC_FOUND)
    message(FATAL_ERROR
        "[ekron_ccg] FPC not found.\n"
        "Download: https://www.freepascal.org/download.html\n"
        "macOS:    brew install fpc")
endif()

if(FPC_VERSION VERSION_LESS "3.2.2")
    message(FATAL_ERROR
        "[ekron_ccg] FPC 3.2.2 or newer required.\n"
        "Found: ${FPC_VERSION} (${FPC_EXECUTABLE})\n"
        "Download 3.2.2: https://sourceforge.net/projects/freepascal/files/")
endif()

if(NOT LAZARUS_FOUND)
    message(FATAL_ERROR
        "[ekron_ccg] lazbuild not found.\n"
        "Download: https://www.lazarus-ide.org\n"
        "macOS:    brew install --cask lazarus")
endif()

execute_process(
    COMMAND "${LAZBUILD_EXECUTABLE}" --version
    OUTPUT_VARIABLE LAZBUILD_VERSION_DETECTED
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET)

string(REGEX MATCH "([0-9]+\\.[0-9]+(\\.[0-9]+)?)"
    _LB_VER_MATCH "${LAZBUILD_VERSION_DETECTED}")
set(LAZBUILD_VERSION "${CMAKE_MATCH_1}")

set(FPC_VERSION_DETECTED "${FPC_VERSION}")
message(STATUS "[ekron_ccg] FPC         ${FPC_VERSION_DETECTED}  (${FPC_EXECUTABLE})")
message(STATUS "[ekron_ccg] lazbuild    ${LAZBUILD_VERSION}  (${LAZBUILD_EXECUTABLE})")
 
# =============================================================================
#  BUILD FUNCTIONS
# =============================================================================
 
# ── Native Lazarus / LCL build (uses lazbuild — no custom defines needed) ─────
function(add_lazarus_build TARGET_NAME LPR_PATH OUTPUT_NAME)
    if(TARGET ${TARGET_NAME})
        message(STATUS "[ekron_ccg] target '${TARGET_NAME}' already defined — skipping")
        return()
    endif()
 
    set(_out "${EKRON_BIN}/${OUTPUT_NAME}")
    add_custom_command(
        OUTPUT  "${_out}"
        COMMAND "${LAZBUILD_EXECUTABLE}"
                "--pcp=${EKRON_BIN}/.lazarus"
                --build-all
                "${LPR_PATH}"
        DEPENDS "${LPR_PATH}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Building ${TARGET_NAME} with lazbuild"
    )
    add_custom_target(${TARGET_NAME} ALL DEPENDS "${_out}")
endfunction()
 
# ── SDL2 build — uses FPC directly, NOT lazbuild ─────────────────────────────
# lazbuild (all versions) does not expose a command-line flag to pass FPC
# defines (-d, --define, --compiler-options — all rejected).
# FPC itself always accepts -dSYMBOL, so we call it directly for this target.
function(add_lazarus_sdl2_build TARGET_NAME LPR_PATH OUTPUT_NAME)
    if(TARGET ${TARGET_NAME})
        message(STATUS "[ekron_ccg] target '${TARGET_NAME}' already defined — skipping")
        return()
    endif()
 
    set(_out "${EKRON_BIN}/${OUTPUT_NAME}")
 
    # Collect SDL include/lib paths for FPC
    set(_sdl_flags "")
    if(SDL2_INCLUDE_DIRS)
        foreach(_inc ${SDL2_INCLUDE_DIRS})
            list(APPEND _sdl_flags "-Fi${_inc}")
        endforeach()
    endif()
 
    add_custom_command(
        OUTPUT  "${_out}"
        COMMAND "${FPC_EXECUTABLE}"
                -dUSE_SDL2
                -Fu${FPC_UNIT_PATHS}
                -o${_out}
                ${_sdl_flags}
                "${LPR_PATH}"
        DEPENDS "${LPR_PATH}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Building ${TARGET_NAME} (SDL2) with FPC ${FPC_VERSION_DETECTED}"
    )
    add_custom_target(${TARGET_NAME} ALL DEPENDS "${_out}")
endfunction()
 
# =============================================================================
#  NATIVE TARGETS
# =============================================================================
add_lazarus_build(
    ccg_desktop
    "${CCG_LCL_PROJECT}"
    "ccg"
)
 
add_lazarus_sdl2_build(
    ccg_sdl
    "${CCG_SDL_PROJECT}"
    "ccg_sdl"
)
 
# =============================================================================
#  CROSS-COMPILATION TARGETS
#
#  These wrap build_windows_macos.sh instead of calling FPC directly (as the
#  generic fpc_add_cross_target()/fpc_cross() helpers would). That script's targets
#  each need vendored SDL2/SDL3 unit paths, cross-toolchain lib dirs, and (for
#  the Linux target) a GCC sysroot found via `brew --prefix` - none of which
#  a plain `fpc -T -P -Fu -o source` invocation provides. A generic cross
#  helper missing the SDL2 unit path alone is a known failure mode in this
#  repo (see BuildFPCSimulator.sh's own comments: "Fatal: Can't find unit
#  SDL2 even though the unit was right there"), so this wraps the real,
#  verified recipe instead of re-deriving it here. build_windows_macos.sh is
#  an interactive menu script; each target below feeds it the right choice
#  non-interactively (same trick `make sdl-*` uses).
#
#  Note there's no "macOS Intel (x86_64)" or generic "Linux x86_64"/"Windows
#  i386"/"Linux ARMHF" target here (unlike the previous version of this
#  file) - build_windows_macos.sh doesn't have a menu option for any of
#  those, so there was never a real recipe backing them.
# =============================================================================

set(_sdl_menu_script "${CMAKE_CURRENT_SOURCE_DIR}/build_windows_macos.sh")
set(_sdl_menu_wrapper "${CMAKE_CURRENT_SOURCE_DIR}/sdl_menu_build.sh")

function(add_sdl_menu_target NAME CHOICE)
    add_custom_target(${NAME}
        COMMAND "${_sdl_menu_wrapper}" "${CHOICE}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Building ${NAME} (build_windows_macos.sh, choice ${CHOICE})"
    )
endfunction()

if(APPLE AND EXISTS "${_sdl_menu_script}")
    add_sdl_menu_target(ccg_sdl_macos              1) # macOS (native)
    add_sdl_menu_target(ccg_sdl_windows             2) # Windows x86_64
    add_sdl_menu_target(ccg_sdl_linux_arm64         3) # Linux ARM64 (SDL2)
    add_sdl_menu_target(ccg_sdl_windows_arm64       4) # Windows ARM64 (SDL2)
    add_sdl_menu_target(ccg_sdl_macos_sdl3          5) # macOS (SDL3 standalone)
    add_sdl_menu_target(ccg_sdl_linux_arm64_sdl3    6) # Linux ARM64 (SDL3)
    add_sdl_menu_target(ccg_sdl_windows_arm64_sdl3  7) # Windows ARM64 (SDL3)
    add_sdl_menu_target(ccg_sdl_all                 8) # all of the above
endif()

# iOS
#
# NOT a plain FPC cross-compile like the targets below - iOS needs, in order:
# an Objective-C shim compiled separately (platformauth_ios_shim.m, for the
# GKLocalPlayer.authenticateHandler block that FPC can't call directly), the
# full set of -Fu unit paths for the fpcupdeluxe -Tios/-Tiphonesim toolchain,
# linking against the vendored SDL2/SDL2_image/SDL2_ttf static libs in
# ios-libs/, and (Simulator only) a two-pass compile to work around FPC
# sometimes finishing a fully-cold compile without writing its ppas.sh link
# script. All of that already lives in build_ios_macos.sh (device) and
# ios/Ekron CCG/BuildFPCSimulator.sh (Simulator, run as an Xcode build phase)
# - reimplementing it here as an add_fpc_cross() call would just be wrong.
# So these targets wrap the real, verified build paths instead of
# reinventing them.
set(IOS_SIMULATOR_NAME "iPhone 17 Pro" CACHE STRING
    "Simulator device name used by the ccg_ios_sim target")

if(APPLE)
    # Device build - still needs CODE_SIGN_IDENTITY edited in
    # build_ios_macos.sh to a real, non-expired "Apple Development: ..."
    # identity (see `security find-identity -p codesigning`), plus a
    # connected/provisioned device.
    if(IOS_SDK)
        add_custom_target(ccg_ios_device
            COMMAND "${CMAKE_CURRENT_SOURCE_DIR}/build_ios_macos.sh"
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            COMMENT "Building Ekron CCG for iOS device (build_ios_macos.sh)"
        )
    endif()

    # Simulator build - goes through Xcode, not a raw fpc invocation. The
    # simulator-ID lookup + xcodebuild call lives in ios_sim_build.sh (also
    # used by `make ios-sim`) rather than inline here, since quoting a
    # multi-step shell pipeline safely through CMake's own command escaping
    # is more trouble than it's worth.
    set(IOS_XCODEPROJ "${CMAKE_CURRENT_SOURCE_DIR}/ios/Ekron CCG/Ekron CCG.xcodeproj")
    if(IOS_SIMULATOR_SDK AND EXISTS "${IOS_XCODEPROJ}")
        add_custom_target(ccg_ios_sim
            COMMAND "${CMAKE_CURRENT_SOURCE_DIR}/ios_sim_build.sh" "${IOS_SIMULATOR_NAME}"
            WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
            COMMENT "Building Ekron CCG for iOS Simulator '${IOS_SIMULATOR_NAME}' (xcodebuild)"
        )
    endif()
endif()
 
# Android - currently blocked (see CLAUDE.md): this repo's FPC toolchain has
# no prebuilt RTL for -Tandroid, and bootstrapping one from source fails on
# an NDK/linker incompatibility. Wraps build_android.sh (which documents and
# hits that failure) rather than a generic cross-compile call that would
# fail the same way with less explanation.
set(_android_script "${CMAKE_CURRENT_SOURCE_DIR}/build_android.sh")
if(EXISTS "${_android_script}")
    add_custom_target(ccg_android
        COMMAND "${_android_script}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Building Ekron CCG for Android (build_android.sh - currently blocked, see CLAUDE.md)"
    )
endif()

# =============================================================================
#  SUMMARY
# =============================================================================
message(STATUS "")
message(STATUS "[ekron_ccg] ──────────────────────────────────────")
message(STATUS "[ekron_ccg]  FPC      : ${FPC_VERSION_DETECTED}  (${FPC_EXECUTABLE})")
message(STATUS "[ekron_ccg]  lazbuild : ${LAZBUILD_VERSION}  (${LAZBUILD_EXECUTABLE})")
message(STATUS "[ekron_ccg]  Targets  :")
message(STATUS "[ekron_ccg]    ccg_desktop   (LCL via lazbuild)")
message(STATUS "[ekron_ccg]    ccg_sdl       (SDL2 via fpc -dUSE_SDL2)")
set(_opt_in_targets
    ccg_sdl_macos ccg_sdl_windows ccg_sdl_linux_arm64 ccg_sdl_windows_arm64
    ccg_sdl_macos_sdl3 ccg_sdl_linux_arm64_sdl3 ccg_sdl_windows_arm64_sdl3 ccg_sdl_all
    ccg_ios_device ccg_ios_sim
    ccg_android)
foreach(_t ${_opt_in_targets})
    if(TARGET ${_t})
        message(STATUS "[ekron_ccg]    ${_t}")
    endif()
endforeach()
message(STATUS "[ekron_ccg]  (all of the above are opt-in - not part of the default 'all' build;")
message(STATUS "[ekron_ccg]   build with e.g. `cmake --build . --target ccg_ios_sim`)")
if(FPC_TARGETS)
    message(STATUS "[ekron_ccg]  fpcupdeluxe cross targets available: ${FPC_TARGETS}")
endif()
message(STATUS "[ekron_ccg] ──────────────────────────────────────")
message(STATUS "")
 