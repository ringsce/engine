cmake_minimum_required(VERSION 3.21 FATAL_ERROR)
project(EKronCCG)
 
# ── Load custom modules ───────────────────────────────────────────────────────
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
 
include(FindSDKs)
include(FindFPC)
include(FindLazarus)
include(FindSDL2)
include(FindSDL3)
 
# ── Project structure ─────────────────────────────────────────────────────────
set(PROJECTS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/Projects")
set(CCG_LCL_PROJECT "${PROJECTS_DIR}/ccg.lpr")
set(CCG_SDL_PROJECT "${PROJECTS_DIR}/ccg_sdl.lpr")
 
set(EKRON_BIN "${CMAKE_CURRENT_BINARY_DIR}")
 
# =============================================================================
#  TOOL DETECTION — FPC 3.2.2+ and Lazarus (lazbuild)
# =============================================================================
 
# ── FreePascal — require 3.2.2 or newer ──────────────────────────────────────
if(NOT FPC_EXECUTABLE)
    find_program(FPC_EXECUTABLE NAMES fpc fpc3
        HINTS /usr/local/bin /opt/homebrew/bin /usr/bin
              "$ENV{HOME}/fpc/bin"
              "C:/fpc/3.2.2/bin" "C:/lazarus/fpc/3.2.2/bin")
endif()
 
if(NOT FPC_EXECUTABLE)
    message(FATAL_ERROR
        "[ekron_ccg] FPC not found.\n"
        "Download: https://www.freepascal.org/download.html\n"
        "macOS:    brew install fpc")
endif()
 
execute_process(
    COMMAND "${FPC_EXECUTABLE}" -iV
    OUTPUT_VARIABLE FPC_VERSION_DETECTED
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET)
 
string(STRIP "${FPC_VERSION_DETECTED}" FPC_VERSION_DETECTED)
 
# Parse major.minor.patch
string(REGEX MATCH "^([0-9]+)\\.([0-9]+)\\.([0-9]+)"
    _FPC_VER_MATCH "${FPC_VERSION_DETECTED}")
set(FPC_VERSION_MAJOR "${CMAKE_MATCH_1}")
set(FPC_VERSION_MINOR "${CMAKE_MATCH_2}")
set(FPC_VERSION_PATCH "${CMAKE_MATCH_3}")
 
# Require >= 3.2.2
if(FPC_VERSION_DETECTED VERSION_LESS "3.2.2")
    message(FATAL_ERROR
        "[ekron_ccg] FPC 3.2.2 or newer required.\n"
        "Found: ${FPC_VERSION_DETECTED} (${FPC_EXECUTABLE})\n"
        "Download 3.2.2: https://sourceforge.net/projects/freepascal/files/")
endif()
 
message(STATUS "[ekron_ccg] FPC         ${FPC_VERSION_DETECTED}  (${FPC_EXECUTABLE})")
 
# ── lazbuild detection ────────────────────────────────────────────────────────
if(NOT LAZBUILD_EXECUTABLE)
    find_program(LAZBUILD_EXECUTABLE NAMES lazbuild lazbuild3
        HINTS /usr/local/bin /opt/homebrew/bin
              /Applications/Lazarus
              "$ENV{HOME}/lazarus"
              "C:/lazarus")
endif()
 
if(NOT LAZBUILD_EXECUTABLE)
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
 
message(STATUS "[ekron_ccg] lazbuild    ${LAZBUILD_VERSION}  (${LAZBUILD_EXECUTABLE})")
 
# ── FPC unit paths (for cross-compile commands) ───────────────────────────────
if(NOT FPC_UNIT_PATHS)
    execute_process(
        COMMAND "${FPC_EXECUTABLE}" -iU
        OUTPUT_VARIABLE _FPC_UNIT_OUT
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    string(STRIP "${_FPC_UNIT_OUT}" FPC_UNIT_PATHS)
endif()
 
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
 
# ── FPC cross-compile helper ──────────────────────────────────────────────────
function(add_fpc_cross TARGET_NAME OUT_FILE CPU OS SOURCE)
    if(TARGET ${TARGET_NAME})
        message(STATUS "[ekron_ccg] target '${TARGET_NAME}' already defined — skipping")
        return()
    endif()
 
    add_custom_command(
        OUTPUT  "${OUT_FILE}"
        COMMAND "${FPC_EXECUTABLE}"
                "-P${CPU}"
                "-T${OS}"
                "-Fu${FPC_UNIT_PATHS}"
                "-o${OUT_FILE}"
                "${SOURCE}"
        DEPENDS "${SOURCE}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
        COMMENT "Cross-compiling ${TARGET_NAME} for ${CPU}-${OS}"
    )
    add_custom_target(${TARGET_NAME} ALL DEPENDS "${OUT_FILE}")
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
#  CROSS-COMPILATION TARGETS  (FPC only — no lazbuild needed)
# =============================================================================
 
# macOS Intel (x86_64)
if(APPLE AND FPC_TARGETS MATCHES "x86_64-darwin")
    add_fpc_cross(ccg_sdl_macos_x64
        "${EKRON_BIN}/ccg_sdl_macos_x64"
        "x86_64" "darwin" "${CCG_SDL_PROJECT}")
endif()
 
# macOS ARM64
if(FPC_TARGETS MATCHES "aarch64-darwin")
    add_fpc_cross(ccg_sdl_macos_arm64
        "${EKRON_BIN}/ccg_sdl_macos_arm64"
        "aarch64" "darwin" "${CCG_SDL_PROJECT}")
endif()
 
# iOS
if(IOS_SDK AND FPC_TARGETS MATCHES "aarch64-ios")
    add_fpc_cross(ccg_ios
        "${EKRON_BIN}/ccg_ios"
        "aarch64" "ios" "${CCG_SDL_PROJECT}")
endif()
 
# Android ARM64
if(ANDROID_NDK AND FPC_TARGETS MATCHES "aarch64-android")
    add_fpc_cross(ccg_android_arm64
        "${EKRON_BIN}/ccg_android_arm64"
        "aarch64" "android" "${CCG_SDL_PROJECT}")
endif()
 
# Linux ARM64 (Raspberry Pi 64-bit)
if(FPC_TARGETS MATCHES "aarch64-linux")
    add_fpc_cross(ccg_linux_arm64
        "${EKRON_BIN}/ccg_linux_arm64"
        "aarch64" "linux" "${CCG_SDL_PROJECT}")
endif()
 
# Linux ARMHF (Raspberry Pi 32-bit)
if(FPC_TARGETS MATCHES "arm-linux")
    add_fpc_cross(ccg_linux_armhf
        "${EKRON_BIN}/ccg_linux_armhf"
        "arm" "linux" "${CCG_SDL_PROJECT}")
endif()
 
# Windows x86_64
if(FPC_TARGETS MATCHES "x86_64-win64")
    add_fpc_cross(ccg_win64
        "${EKRON_BIN}/ccg_win64.exe"
        "x86_64" "win64" "${CCG_SDL_PROJECT}")
endif()
 
# Windows i386
if(FPC_TARGETS MATCHES "i386-win32")
    add_fpc_cross(ccg_win32
        "${EKRON_BIN}/ccg_win32.exe"
        "i386" "win32" "${CCG_SDL_PROJECT}")
endif()
 
# Linux x86_64
if(FPC_TARGETS MATCHES "x86_64-linux")
    add_fpc_cross(ccg_linux_x64
        "${EKRON_BIN}/ccg_linux_x64"
        "x86_64" "linux" "${CCG_SDL_PROJECT}")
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
foreach(_t
    ccg_sdl_macos_x64 ccg_sdl_macos_arm64
    ccg_ios ccg_android_arm64
    ccg_linux_arm64 ccg_linux_armhf
    ccg_win64 ccg_win32 ccg_linux_x64)
    if(TARGET ${_t})
        message(STATUS "[ekron_ccg]    ${_t}")
    endif()
endforeach()
message(STATUS "[ekron_ccg] ──────────────────────────────────────")
message(STATUS "")
 