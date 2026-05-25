cmake_minimum_required(VERSION 3.21 FATAL_ERROR)

# ── Subproject identity ────────────────────────────────────────────────────────
# APP_NAME can be overridden from the command line; defaults to "Valkyrie"
if(NOT DEFINED APP_NAME)
    set(APP_NAME Valkyrie)
endif()
project(${APP_NAME})

# ── NOTE: CMAKE_CURRENT_SOURCE_DIR vs CMAKE_SOURCE_DIR ───────────────────────
# When this file is included via add_subdirectory(), CMAKE_SOURCE_DIR still
# points to the ROOT project.  All path lookups MUST use
# CMAKE_CURRENT_SOURCE_DIR so they resolve inside sb_rpg/.
set(SBRPG_DIR ${CMAKE_CURRENT_SOURCE_DIR})
set(SBRPG_BINARY_DIR ${CMAKE_CURRENT_BINARY_DIR})

# ── Inherit C++17 from parent (already set in root CMakeLists.txt) ─────────────
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ── Module / prefix paths (relative to this subproject) ──────────────────────
list(APPEND CMAKE_MODULE_PATH "${SBRPG_DIR}/cmake")
list(APPEND CMAKE_PREFIX_PATH "${SBRPG_DIR}/cmake")

# ── IDE settings ──────────────────────────────────────────────────────────────
set_property(GLOBAL PROPERTY USE_FOLDERS ON)
if(CMAKE_VERSION VERSION_GREATER_EQUAL "3.6")
    set_property(DIRECTORY ${SBRPG_DIR}
        PROPERTY VS_STARTUP_PROJECT ${APP_NAME})
endif()

# ── Platform flags inherited from parent ──────────────────────────────────────
# The root CMakeLists.txt already set: IS_IOS, IS_ANDROID, IS_ANBERNIC,
# IS_MACOS, IS_DESKTOP_LINUX, ARCH_AMD64, ARCH_AARCH64, ARCH_NAME.
# We do NOT re-detect compilers or re-run platform checks here.
# ──────────────────────────────────────────────────────────────────────────────

# ============================================================================
# Self-contained platform detection
# ============================================================================
# Re-derives every IS_* flag from CMake's own built-in variables (APPLE,
# WIN32, UNIX, CMAKE_SYSTEM_NAME, CMAKE_SYSTEM_PROCESSOR) so the result is
# always correct whether this file is used as a root project or included via
# add_subdirectory().  Calling this macro overwrites any stale value the
# parent scope may have left behind (e.g. IS_MACOS=TRUE on a Linux host).
# ─────────────────────────────────────────────────────────────────────────────
macro(sbrpg_detect_platform)
    # Reset every flag so no stale parent-scope value survives
    set(IS_IOS           FALSE)
    set(IS_MACOS         FALSE)
    set(IS_ANDROID       FALSE)
    set(IS_WINDOWS       FALSE)
    set(IS_LINUX_AMD64   FALSE)
    set(IS_LINUX_ARM64   FALSE)
    set(IS_ANBERNIC      FALSE)
    set(IS_DESKTOP_LINUX FALSE)
    set(ARCH_NAME        "unknown")

    # ── iOS ──────────────────────────────────────────────────────────────────
    if(APPLE AND CMAKE_SYSTEM_NAME STREQUAL "iOS")
        set(IS_IOS TRUE)
        set(ARCH_NAME "arm64")
        add_compile_definitions(IOS_BUILD)
        message(STATUS "[sb_rpg] Platform : iOS  arm64")

    # ── macOS ────────────────────────────────────────────────────────────────
    elseif(APPLE)
        set(IS_MACOS TRUE)
        if(CMAKE_OSX_ARCHITECTURES MATCHES "arm64;x86_64|x86_64;arm64")
            set(ARCH_NAME "universal")
        elseif(CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64")
            set(ARCH_NAME "x86_64")
        else()
            set(ARCH_NAME "arm64")   # default: Apple Silicon
        endif()
        add_compile_definitions(MACOS_BUILD)
        message(STATUS "[sb_rpg] Platform : macOS  ${ARCH_NAME}")

    # ── Android (NDK toolchain sets CMAKE_SYSTEM_NAME=Android) ───────────────
    elseif(CMAKE_SYSTEM_NAME STREQUAL "Android")
        set(IS_ANDROID TRUE)
        set(ARCH_NAME "${ANDROID_ABI}")
        add_compile_definitions(ANDROID_BUILD)
        message(STATUS "[sb_rpg] Platform : Android  ${ANDROID_ABI}")

    # ── Windows 7+ ───────────────────────────────────────────────────────────
    elseif(WIN32)
        set(IS_WINDOWS TRUE)
        if(CMAKE_SYSTEM_PROCESSOR MATCHES "ARM64|aarch64")
            set(ARCH_NAME "arm64")
        else()
            set(ARCH_NAME "x86_64")
        endif()
        add_compile_definitions(WINDOWS_BUILD)
        message(STATUS "[sb_rpg] Platform : Windows  ${ARCH_NAME}")

    # ── Linux / Anbernic ─────────────────────────────────────────────────────
    elseif(UNIX AND NOT APPLE)
        # Anbernic handheld — detected via device-tree model/compatible strings
        set(_DT_MODEL  "/sys/firmware/devicetree/base/model")
        set(_DT_COMPAT "/sys/firmware/devicetree/base/compatible")
        set(_DEV_MODEL_LC "")
        set(_DEV_COMPAT_LC "")
        if(EXISTS "${_DT_MODEL}")
            file(READ "${_DT_MODEL}" _DEV_MODEL)
            string(TOLOWER "${_DEV_MODEL}" _DEV_MODEL_LC)
        endif()
        if(EXISTS "${_DT_COMPAT}")
            file(READ "${_DT_COMPAT}" _DEV_COMPAT)
            string(TOLOWER "${_DEV_COMPAT}" _DEV_COMPAT_LC)
        endif()

        if((_DEV_MODEL_LC  MATCHES "anbernic|rg[0-9]") OR
           (_DEV_COMPAT_LC MATCHES "anbernic|rg[0-9]|rockchip,rk35"))
            set(IS_ANBERNIC TRUE)
            set(ARCH_NAME "arm64")
            add_compile_definitions(ANBERNIC_BUILD LINUX_ARM64_BUILD)
            message(STATUS "[sb_rpg] Platform : Anbernic  aarch64  (Rockchip)")
        else()
            set(IS_DESKTOP_LINUX TRUE)
            if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64)$")
                set(IS_LINUX_AMD64 TRUE)
                set(ARCH_NAME "x86_64")
                add_compile_definitions(LINUX_AMD64_BUILD)
                message(STATUS "[sb_rpg] Platform : Linux  x86_64 (AMD64)")
            elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|ARM64)$")
                set(IS_LINUX_ARM64 TRUE)
                set(ARCH_NAME "arm64")
                add_compile_definitions(LINUX_ARM64_BUILD)
                message(STATUS "[sb_rpg] Platform : Linux  aarch64 (ARM64)")
            else()
                set(ARCH_NAME "${CMAKE_SYSTEM_PROCESSOR}")
                message(WARNING "[sb_rpg] Unknown Linux arch: ${CMAKE_SYSTEM_PROCESSOR}")
            endif()
        endif()
    endif()
endmacro()

# Run immediately — overwrites any stale parent-scope IS_* values
sbrpg_detect_platform()

# ============================================================================
# Exclude Guix profile from ALL CMake package searches  (sb_rpg)
# ============================================================================
# Guix installs its packages under ~/.guix-profile and /gnu/store.
# Its cmake config files (e.g. Qt6Config.cmake) are built against Guix's own
# CMake, which has a different internal ABI than the system CMake (apt/dnf).
# Mixing them causes hard errors such as:
#   cmake_path CONVERT must be called with three or four arguments
#
# This block strips every Guix path from CMake's search lists so that only
# system packages are used for this subproject.
#
# Override at configure time if you intentionally want a Guix package:
#   cmake -DQt6_DIR=/home/pedro/.guix-profile/lib/cmake/Qt6 ..
# ─────────────────────────────────────────────────────────────────────────────
if(UNIX AND NOT APPLE)

    # Pattern that matches any Guix-managed path
    set(_GUIX_PAT "\\.guix-profile|/gnu/store|/gnu/profiles")

    # ── 1. Filter CMAKE_PREFIX_PATH (CMake cache / parent scope) ─────────────
    set(_SBRPG_CLEAN_PREFIX "")
    foreach(_p IN LISTS CMAKE_PREFIX_PATH)
        if(NOT _p MATCHES "${_GUIX_PAT}")
            list(APPEND _SBRPG_CLEAN_PREFIX "${_p}")
        endif()
    endforeach()
    set(CMAKE_PREFIX_PATH "${_SBRPG_CLEAN_PREFIX}")

    # ── 2. Filter $ENV{CMAKE_PREFIX_PATH} (colon-separated on Unix) ──────────
    # CMake automatically reads this env-var; we intercept it and override
    # CMAKE_PREFIX_PATH with a Guix-free version before any find_package runs.
    if(DEFINED ENV{CMAKE_PREFIX_PATH})
        string(REPLACE ":" ";" _SBRPG_ENV_PREFIX "$ENV{CMAKE_PREFIX_PATH}")
        foreach(_p IN LISTS _SBRPG_ENV_PREFIX)
            if(NOT _p MATCHES "${_GUIX_PAT}")
                list(APPEND _SBRPG_CLEAN_PREFIX "${_p}")
            endif()
        endforeach()
        list(REMOVE_DUPLICATES _SBRPG_CLEAN_PREFIX)
        set(CMAKE_PREFIX_PATH "${_SBRPG_CLEAN_PREFIX}")
    endif()

    # ── 3. CMAKE_IGNORE_PATH — available from CMake 3.23 ─────────────────────
    # Tells find_library / find_path / find_program to skip these directories.
    if(CMAKE_VERSION VERSION_GREATER_EQUAL "3.23")
        set(_GUIX_HOME "$ENV{HOME}/.guix-profile")
        list(APPEND CMAKE_IGNORE_PATH
            "${_GUIX_HOME}"
            "${_GUIX_HOME}/bin"
            "${_GUIX_HOME}/lib"
            "${_GUIX_HOME}/lib/cmake"
            "${_GUIX_HOME}/include"
            "${_GUIX_HOME}/share"
            "${_GUIX_HOME}/share/cmake"
            "/gnu/store"
            "/gnu/profiles"
        )
        message(STATUS "[sb_rpg] Guix excluded via CMAKE_IGNORE_PATH")
    else()
        message(STATUS "[sb_rpg] Guix excluded via CMAKE_PREFIX_PATH filter (CMake < 3.23)")
    endif()

    # ── 4. Force Qt6_DIR to the system installation ───────────────────────────
    # If Qt6_DIR is already set (cache from a previous run or -D flag) and it
    # points into Guix, reset it to the system location.
    if(DEFINED Qt6_DIR AND Qt6_DIR MATCHES "${_GUIX_PAT}")
        message(STATUS "[sb_rpg] Qt6_DIR pointed to Guix — resetting to system Qt6")
        unset(Qt6_DIR CACHE)
    endif()

    if(NOT DEFINED Qt6_DIR OR Qt6_DIR STREQUAL "")
        foreach(_qt6_sys_hint IN ITEMS
                "/usr/lib/x86_64-linux-gnu/cmake/Qt6"    # Debian/Ubuntu amd64
                "/usr/lib/aarch64-linux-gnu/cmake/Qt6"   # Debian/Ubuntu arm64
                "/usr/lib/arm-linux-gnueabihf/cmake/Qt6" # Debian/Ubuntu armhf
                "/usr/lib64/cmake/Qt6"                   # Fedora / RHEL amd64
                "/usr/share/cmake/Qt6")                  # fallback
            if(EXISTS "${_qt6_sys_hint}/Qt6Config.cmake")
                set(Qt6_DIR "${_qt6_sys_hint}"
                    CACHE PATH "Qt6 CMake config dir — system Qt6 (Guix excluded)" FORCE)
                message(STATUS "[sb_rpg] Qt6_DIR (system) → ${Qt6_DIR}")
                break()
            endif()
        endforeach()
    endif()

    # ── 5. Log the effective prefix path for debugging ────────────────────────
    message(STATUS "[sb_rpg] CMAKE_PREFIX_PATH (Guix-free) = ${CMAKE_PREFIX_PATH}")

endif() # UNIX AND NOT APPLE
# ── End Guix exclusion ────────────────────────────────────────────────────────

# ── Apple deployment target (inherit from parent, or set if standalone) ───────
if(APPLE AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
        set(CMAKE_OSX_DEPLOYMENT_TARGET "18.0")
    else()
        set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0")
    endif()
endif()

# ── Build options ─────────────────────────────────────────────────────────────
option(STANDALONE              "Skip base/ folder and use content/ instead"   ON)
option(FORCE_COLOR_OUTPUT      "Always produce ANSI-colored output (Clang)"   OFF)
option(USE_PRECOMPILED_HEADERS "Use precompiled headers"                       ON)
option(OPENAL                  "Use OpenAL soft instead of XAudio2"            OFF)
option(FFMPEG                  "Use FFMPEG to render Bink videos"              OFF)
option(BINKDEC                 "Use libbinkdec to render Bink videos"          ON)
option(ONATIVE                 "Optimize for the host CPU"                     ON)
option(WINDOWS10               "Build for Windows 10+"                        ON)
option(USE_SYSTEM_ZLIB         "Use system zlib"                               OFF)
option(USE_SYSTEM_RAPIDJSON    "Use system rapidjson"                          OFF)
option(USE_SDL3                "Prefer SDL3 over SDL2"                         OFF)
option(USE_KCC                 "Use Kayte C Compiler for game scripts"        OFF)
option(USE_QT6                 "Use Qt6 GUI framework"                        ON)
option(BUILD_TOOLS             "Build developer tools"                         ON)
option(BUILD_TOOL_DEBUGGER     "Build the Kayte script debugger"              ON)
option(BUILD_TOOL_INSTALLER    "Build the Qt6 cross-compile installer GUI"    ON)
option(BUILD_DEB               "Build a .deb package (requires Debian 12+)"  OFF)

# ============================================================================
# Debian 12+ detection
# ============================================================================
# Reads /etc/os-release so we can enable .deb packaging only on Debian Bookworm
# (version 12) or later.  Ubuntu and other derivatives are intentionally
# excluded — they have their own packaging pipelines.
# ─────────────────────────────────────────────────────────────────────────────
set(IS_DEBIAN         FALSE)
set(DEBIAN_VERSION    0)
set(IS_DEBIAN_12_PLUS FALSE)

if(UNIX AND NOT APPLE)
    if(EXISTS "/etc/os-release")
        file(READ "/etc/os-release" _OS_RELEASE_CONTENT)
        # Match only pure Debian (ID=debian), not Ubuntu (ID=ubuntu)
        if(_OS_RELEASE_CONTENT MATCHES "(^|\n)ID=debian(\n|$)")
            set(IS_DEBIAN TRUE)
            string(REGEX MATCH "VERSION_ID=\"([0-9]+)\"" _VER_MATCH
                "${_OS_RELEASE_CONTENT}")
            if(CMAKE_MATCH_1)
                set(DEBIAN_VERSION "${CMAKE_MATCH_1}")
                if(DEBIAN_VERSION GREATER_EQUAL 12)
                    set(IS_DEBIAN_12_PLUS TRUE)
                    message(STATUS
                        "[sb_rpg] Debian ${DEBIAN_VERSION} detected — .deb packaging available  (-DBUILD_DEB=ON)")
                else()
                    message(STATUS
                        "[sb_rpg] Debian ${DEBIAN_VERSION} detected — upgrade to 12+ (Bookworm) to enable .deb")
                endif()
            endif()
        endif()
    endif()
endif()

# ── Qt6 ───────────────────────────────────────────────────────────────────────

set(QT6_ENABLED FALSE)
if(IS_IOS OR IS_ANDROID)
    message(STATUS "[sb_rpg] Qt6 disabled — not supported on iOS/Android")
elseif(USE_QT6)
    if(IS_MACOS OR IS_DESKTOP_LINUX)
        find_package(Qt6 QUIET COMPONENTS Core Gui Widgets)
        if(Qt6_FOUND)
            message(STATUS "[sb_rpg] Qt6 ${Qt6_VERSION} found and enabled")
            set(QT6_ENABLED TRUE)
            add_definitions(-DUSE_QT6)
        else()
            message(WARNING
                "[sb_rpg] Qt6 not found (USE_QT6=ON).\n"
                "  Debian/Ubuntu : sudo apt install qt6-base-dev\n"
                "  Fedora/RHEL   : sudo dnf install qt6-qtbase-devel\n"
                "  Override path : cmake -DQt6_DIR=/usr/lib/x86_64-linux-gnu/cmake/Qt6 ..\n"
                "  Continuing without Qt6.")
        endif()
    elseif(IS_ANBERNIC)
        find_package(Qt6 QUIET COMPONENTS Core Gui Widgets)
        if(Qt6_FOUND)
            message(STATUS "[sb_rpg] Qt6 ${Qt6_VERSION} found on Anbernic")
            set(QT6_ENABLED TRUE)
            add_definitions(-DUSE_QT6)
        else()
            message(STATUS "[sb_rpg] Qt6 not available on Anbernic")
        endif()
    endif()
else()
    message(STATUS "[sb_rpg] Qt6 disabled (USE_QT6=OFF)")
endif()

# ── KCC ───────────────────────────────────────────────────────────────────────
if(USE_KCC)
    find_package(KCC QUIET)
    if(KCC_FOUND)
        message(STATUS "[sb_rpg] KCC found — game scripts enabled")
        add_definitions(-DUSE_KCC_SCRIPTS)
        set(KCC_SCRIPT_SOURCES "")
        if(KCC_SCRIPT_SOURCES)
            kcc_compile_files(KCC_COMPILED_OBJECTS ${KCC_SCRIPT_SOURCES})
        endif()
    else()
        message(WARNING "[sb_rpg] KCC not found — building without KCC scripts")
    endif()
endif()

# ============================================================================
# SOURCE FILE COLLECTION
# All path checks use SBRPG_DIR (= CMAKE_CURRENT_SOURCE_DIR) so they
# resolve inside sb_rpg/, not the root project folder.
# ============================================================================
message(STATUS "")
message(STATUS "[sb_rpg] Collecting source files...")

set(VALKYRIE_SOURCES
    src/ai.cpp
    src/api.cpp
    src/camera.cpp
    src/commands.cpp
    src/credits.cpp
    src/gamepad.cpp
    src/AnbernicConfig.cpp
    srv/serverRegistration.cpp
)

# Prefix every source with the subproject dir so CMake finds them correctly
list(TRANSFORM VALKYRIE_SOURCES PREPEND "${SBRPG_DIR}/")

# ── main.cpp ──────────────────────────────────────────────────────────────────
if(EXISTS "${SBRPG_DIR}/main.cpp")
    list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/main.cpp")
    message(STATUS "  [OK] main.cpp (root)")
elseif(EXISTS "${SBRPG_DIR}/src/main.cpp")
    list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/src/main.cpp")
    message(STATUS "  [OK] main.cpp (src/)")
else()
    message(FATAL_ERROR
        "[sb_rpg] main.cpp not found.\n"
        "Expected at:\n"
        "  ${SBRPG_DIR}/main.cpp\n"
        "  ${SBRPG_DIR}/src/main.cpp")
endif()

# ── game_utils.cpp ────────────────────────────────────────────────────────────
if(EXISTS "${SBRPG_DIR}/game_utils.cpp")
    list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/game_utils.cpp")
    message(STATUS "  [OK] game_utils.cpp (root)")
elseif(EXISTS "${SBRPG_DIR}/src/game_utils.cpp")
    list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/src/game_utils.cpp")
    message(STATUS "  [OK] game_utils.cpp (src/)")
else()
    message(FATAL_ERROR
        "[sb_rpg] game_utils.cpp not found.\n"
        "Expected at:\n"
        "  ${SBRPG_DIR}/game_utils.cpp\n"
        "  ${SBRPG_DIR}/src/game_utils.cpp")
endif()

# ── Qt6 GUI sources ───────────────────────────────────────────────────────────
if(QT6_ENABLED)
    if(EXISTS "${SBRPG_DIR}/src/SDLWidget.cpp")
        list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/src/SDLWidget.cpp")
        message(STATUS "  [OK] SDLWidget.cpp")
    else()
        message(FATAL_ERROR "[sb_rpg] src/SDLWidget.cpp not found (required when Qt6 is ON)")
    endif()

    if(EXISTS "${SBRPG_DIR}/src/MainWindow.cpp")
        list(APPEND VALKYRIE_SOURCES "${SBRPG_DIR}/src/MainWindow.cpp")
        message(STATUS "  [OK] MainWindow.cpp")
    else()
        message(FATAL_ERROR "[sb_rpg] src/MainWindow.cpp not found (required when Qt6 is ON)")
    endif()
endif()

# ── KCC compiled objects ──────────────────────────────────────────────────────
if(KCC_FOUND AND KCC_COMPILED_OBJECTS)
    list(APPEND VALKYRIE_SOURCES ${KCC_COMPILED_OBJECTS})
endif()

# ── Headers ───────────────────────────────────────────────────────────────────
set(VALKYRIE_INCLUDES
    "${SBRPG_DIR}/game_utils.h"
    "${SBRPG_DIR}/src/ai.h"
    "${SBRPG_DIR}/src/api.h"
    "${SBRPG_DIR}/src/commands.h"
    "${SBRPG_DIR}/src/gamepad.h"
    "${SBRPG_DIR}/src/ANBERNIC_CONFIG.h"
    "${SBRPG_DIR}/srv/serverRegistration.h"
    "${SBRPG_DIR}/src/MainWindow.h"
)
if(QT6_ENABLED)
    list(APPEND VALKYRIE_INCLUDES
        "${SBRPG_DIR}/src/SDLWidget.h"
        "${SBRPG_DIR}/src/MainWindow.h"
    )
endif()

list(LENGTH VALKYRIE_SOURCES _src_count)
message(STATUS "  ${_src_count} source files collected")
message(STATUS "")

# ============================================================================
# SDL  (desktop / Anbernic — iOS and Android handled separately below)
# ============================================================================
if(NOT IS_IOS AND NOT IS_ANDROID)
    if(USE_SDL3)
        find_package(SDL3 QUIET)
        if(SDL3_FOUND)
            message(STATUS "[sb_rpg] SDL3 found")
            include_directories(${SDL3_INCLUDE_DIRS})
            list(APPEND EXTRA_LIBS ${SDL3_LIBRARIES})
            add_definitions(-DUSE_SDL3)
            find_package(SDL3_image QUIET)
            if(SDL3_image_FOUND)
                include_directories(${SDL3_IMAGE_INCLUDE_DIRS})
                list(APPEND EXTRA_LIBS ${SDL3_IMAGE_LIBRARIES})
            else()
                find_package(SDL2_image REQUIRED)
                include_directories(${SDL2_IMAGE_INCLUDE_DIRS})
                list(APPEND EXTRA_LIBS ${SDL2_IMAGE_LIBRARIES})
            endif()
        else()
            message(WARNING "[sb_rpg] SDL3 not found — falling back to SDL2")
            set(USE_SDL3 OFF)
        endif()
    endif()

    if(NOT USE_SDL3)
        if(APPLE)
            list(PREPEND CMAKE_PREFIX_PATH
                "/opt/homebrew/opt/sdl2"
                "/opt/homebrew/opt/sdl2_image")
            set(SDL2_DIR "/opt/homebrew/opt/sdl2/lib/cmake/SDL2")
        endif()
        find_package(SDL2 REQUIRED)
        message(STATUS "[sb_rpg] SDL2 found: ${SDL2_DIR}")

        # SDL2_image
        if(APPLE)
            set(SDL2_IMAGE_DIR "/opt/homebrew/opt/sdl2_image/lib/cmake/SDL2_image")
            find_package(SDL2_image QUIET PATHS ${SDL2_IMAGE_DIR})
        else()
            find_package(SDL2_image QUIET)
        endif()

        if(NOT SDL2_image_FOUND)
            find_package(PkgConfig QUIET)
            if(PKG_CONFIG_FOUND)
                pkg_check_modules(SDL2_IMAGE QUIET SDL2_image)
            endif()
        endif()

        if(NOT SDL2_image_FOUND AND NOT SDL2_IMAGE_FOUND)
            find_path(SDL2_IMAGE_INCLUDE_DIR SDL_image.h
                PATHS
                    /opt/homebrew/opt/sdl2_image/include/SDL2
                    /usr/include/SDL2
                    /usr/local/include/SDL2)
            find_library(SDL2_IMAGE_LIBRARY
                NAMES SDL2_image libSDL2_image
                PATHS
                    /opt/homebrew/opt/sdl2_image/lib
                    /usr/lib /usr/local/lib)
            if(SDL2_IMAGE_INCLUDE_DIR AND SDL2_IMAGE_LIBRARY)
                set(SDL2_IMAGE_FOUND TRUE)
                set(SDL2_IMAGE_LIBRARIES ${SDL2_IMAGE_LIBRARY})
                set(SDL2_IMAGE_INCLUDE_DIRS ${SDL2_IMAGE_INCLUDE_DIR})
            else()
                message(FATAL_ERROR "[sb_rpg] SDL2_image not found")
            endif()
        endif()

        if(TARGET SDL2::SDL2)
            list(APPEND EXTRA_LIBS SDL2::SDL2)
        else()
            include_directories(${SDL2_INCLUDE_DIRS})
            list(APPEND EXTRA_LIBS ${SDL2_LIBRARIES})
        endif()

        if(TARGET SDL2_image::SDL2_image)
            list(APPEND EXTRA_LIBS SDL2_image::SDL2_image)
        else()
            include_directories(${SDL2_IMAGE_INCLUDE_DIRS})
            list(APPEND EXTRA_LIBS ${SDL2_IMAGE_LIBRARIES})
        endif()
    endif()
endif()

# ============================================================================
# Platform-specific libraries
# ============================================================================
if(IS_IOS)
    # Metal is the primary graphics API on both iOS and macOS.
    # Use CMAKE_OSX_SYSROOT so the search targets the correct iOS SDK.
    find_library(METAL_FRAMEWORK Metal
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)
    find_library(METALKIT_FRAMEWORK MetalKit
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)
    find_library(FOUNDATION_FRAMEWORK   Foundation    REQUIRED)
    find_library(QUARTZCORE_FRAMEWORK   QuartzCore    REQUIRED)
    find_library(UIKIT_FRAMEWORK        UIKit         REQUIRED)
    find_library(AVFOUNDATION_FRAMEWORK AVFoundation  REQUIRED)
    find_library(COREHAPTICS_FRAMEWORK  CoreHaptics   REQUIRED)
    find_library(GAMECTRL_FRAMEWORK     GameController REQUIRED)
    find_library(AUDIOTOOLBOX_FRAMEWORK AudioToolbox  REQUIRED)
    find_library(COREAUDIO_FRAMEWORK    CoreAudio     REQUIRED)
    list(APPEND EXTRA_LIBS
        ${METAL_FRAMEWORK} ${METALKIT_FRAMEWORK}
        ${FOUNDATION_FRAMEWORK} ${QUARTZCORE_FRAMEWORK}
        ${UIKIT_FRAMEWORK} ${AVFOUNDATION_FRAMEWORK}
        ${COREHAPTICS_FRAMEWORK} ${GAMECTRL_FRAMEWORK}
        ${AUDIOTOOLBOX_FRAMEWORK} ${COREAUDIO_FRAMEWORK})

    # SDL2 static lib for iOS
    set(_SDL2_IOS_LIB "${SBRPG_DIR}/lib/ios/libSDL2.a")
    if(SDL2_IOS_DIR AND EXISTS "${SDL2_IOS_DIR}/libSDL2.a")
        set(_SDL2_IOS_LIB "${SDL2_IOS_DIR}/libSDL2.a")
    endif()
    if(NOT EXISTS "${_SDL2_IOS_LIB}")
        include("${SBRPG_DIR}/cmake/DownloadSDL2iOS.cmake")
    endif()
    if(NOT TARGET SDL2::SDL2)
        add_library(SDL2::SDL2 STATIC IMPORTED)
        set_target_properties(SDL2::SDL2 PROPERTIES
            IMPORTED_LOCATION "${_SDL2_IOS_LIB}")
    endif()
    list(APPEND EXTRA_LIBS SDL2::SDL2)

elseif(IS_ANDROID)
    find_library(ANDROID_LIB  android  REQUIRED)
    find_library(LOG_LIB      log      REQUIRED)
    find_library(EGL_LIB      EGL      REQUIRED)
    find_library(GLES3_LIB    GLESv3)
    find_library(GLES2_LIB    GLESv2   REQUIRED)
    find_library(OPENSLES_LIB OpenSLES REQUIRED)
    find_library(ZLIB_LIB     z        REQUIRED)
    list(APPEND EXTRA_LIBS
        ${ANDROID_LIB} ${LOG_LIB} ${EGL_LIB}
        ${OPENSLES_LIB} ${ZLIB_LIB})
    if(GLES3_LIB)
        list(APPEND EXTRA_LIBS ${GLES3_LIB})
        add_definitions(-DUSE_GLES3)
    else()
        list(APPEND EXTRA_LIBS ${GLES2_LIB})
    endif()

    if(EXISTS "${SBRPG_DIR}/third_party/SDL2/CMakeLists.txt")
        add_subdirectory("${SBRPG_DIR}/third_party/SDL2")
        list(APPEND EXTRA_LIBS SDL2-static SDL2main)
    else()
        FetchContent_Declare(SDL2_android
            GIT_REPOSITORY https://github.com/libsdl-org/SDL.git
            GIT_TAG        release-2.30.3)
        FetchContent_MakeAvailable(SDL2_android)
        list(APPEND EXTRA_LIBS SDL2-static SDL2main)
    endif()

elseif(WIN32)
    # ── Windows 7+ version detection ─────────────────────────────────────────
    # CMAKE_SYSTEM_VERSION is "major.minor.build" on Windows (e.g. "6.1.7601")
    add_definitions(-DWINDOWS)
    string(REPLACE "." ";" _WIN_VER_PARTS "${CMAKE_SYSTEM_VERSION}")
    list(GET _WIN_VER_PARTS 0 WIN_VER_MAJOR)
    list(GET _WIN_VER_PARTS 1 WIN_VER_MINOR)

    if(WIN_VER_MAJOR LESS 6 OR
       (WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR LESS 1))
        message(FATAL_ERROR
            "[sb_rpg] Windows 7 (6.1) or later is required.\n"
            "Detected: ${CMAKE_SYSTEM_VERSION}\n"
            "Upgrade Windows or pass -DCMAKE_SYSTEM_VERSION to override.")
    endif()

    # Map version → human-readable name and WinAPI surface level
    if(WIN_VER_MAJOR EQUAL 10)
        set(_WIN_NAME "Windows 10/11")
        add_compile_definitions(_WIN32_WINNT=0x0A00)   # Win10+
    elseif(WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR EQUAL 3)
        set(_WIN_NAME "Windows 8.1")
        add_compile_definitions(_WIN32_WINNT=0x0603)
    elseif(WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR EQUAL 2)
        set(_WIN_NAME "Windows 8")
        add_compile_definitions(_WIN32_WINNT=0x0602)
    else()
        set(_WIN_NAME "Windows 7")
        add_compile_definitions(_WIN32_WINNT=0x0601)   # Win7 minimum
    endif()
    add_compile_definitions(WIN32_LEAN_AND_MEAN NOMINMAX)
    message(STATUS "[sb_rpg] Windows  : ${_WIN_NAME}  (${CMAKE_SYSTEM_VERSION})")

    find_path(DIRECTX9_INCLUDE_DIR  d3d9.h PATHS "C:/DXSDK/Include")
    find_library(DIRECTX9_LIBRARY   d3d9   PATHS "C:/DXSDK/Lib/x86")
    if(DIRECTX9_INCLUDE_DIR AND DIRECTX9_LIBRARY)
        include_directories(${DIRECTX9_INCLUDE_DIR})
        list(APPEND EXTRA_LIBS ${DIRECTX9_LIBRARY})
    endif()

elseif(IS_MACOS AND APPLE)
    # ── macOS ─────────────────────────────────────────────────────────────────
    # Vulkan/MoltenVK removed: this engine renders via SDL_Renderer (Metal-
    # backed on macOS), so no Vulkan loader is linked. The Apple frameworks
    # below (Metal/MetalKit/Foundation/QuartzCore) are what SDL's Metal
    # renderer needs.

    # ── Apple frameworks (macOS only — Linux/Windows never reach this block) ──
    # Explicitly search the SDK sysroot so find_library works with any Xcode
    # toolchain or Command Line Tools installation, including cross-compile SDKs.
    find_library(METAL_FRAMEWORK Metal
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)
    find_library(METALKIT_FRAMEWORK MetalKit
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)
    find_library(FOUNDATION_FRAMEWORK Foundation
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)
    find_library(QUARTZCORE_FRAMEWORK QuartzCore
        PATHS
            ${CMAKE_OSX_SYSROOT}/System/Library/Frameworks
            /System/Library/Frameworks
        REQUIRED)

    if(NOT METAL_FRAMEWORK)
        message(FATAL_ERROR
            "[sb_rpg] Metal.framework not found.\n"
            "Ensure Xcode or Command Line Tools are installed:\n"
            "  xcode-select --install")
    endif()
    if(NOT METALKIT_FRAMEWORK)
        message(FATAL_ERROR
            "[sb_rpg] MetalKit.framework not found.\n"
            "Ensure Xcode (full IDE, not just CLT) is installed.")
    endif()

    message(STATUS "[sb_rpg] Metal          : ${METAL_FRAMEWORK}")
    message(STATUS "[sb_rpg] MetalKit       : ${METALKIT_FRAMEWORK}")
    find_package(CURL REQUIRED)
    list(APPEND EXTRA_LIBS
        ${METAL_FRAMEWORK} ${METALKIT_FRAMEWORK}
        ${FOUNDATION_FRAMEWORK} ${QUARTZCORE_FRAMEWORK}
        ${CURL_LIBRARIES})

elseif(IS_LINUX_AMD64 AND UNIX AND NOT APPLE)
    # ── Linux x86_64 ──────────────────────────────────────────────────────────
    # Vulkan removed: rendering goes through SDL_Renderer (OpenGL-backed).
    find_package(Threads REQUIRED)
    list(APPEND EXTRA_LIBS Threads::Threads)

    find_package(X11 REQUIRED)
    include_directories(${X11_INCLUDE_DIR})
    list(APPEND EXTRA_LIBS ${X11_LIBRARIES})

    # libcurl — required by srv/serverRegistration.cpp
    find_package(CURL REQUIRED)
    include_directories(${CURL_INCLUDE_DIRS})
    list(APPEND EXTRA_LIBS CURL::libcurl)

    message(STATUS "[sb_rpg] Linux AMD64  : X11 + libcurl ${CURL_VERSION_STRING}")

elseif(IS_LINUX_ARM64 AND UNIX AND NOT APPLE)
    # ── Linux aarch64 ─────────────────────────────────────────────────────────
    # Vulkan removed: rendering goes through SDL_Renderer (OpenGL/GLES-backed).
    find_package(Threads REQUIRED)
    list(APPEND EXTRA_LIBS Threads::Threads)

    # libcurl — required by srv/serverRegistration.cpp
    find_package(CURL REQUIRED)
    include_directories(${CURL_INCLUDE_DIRS})
    list(APPEND EXTRA_LIBS CURL::libcurl)

    # X11 is optional on ARM64 — Wayland compositors may not provide it
    find_package(X11 QUIET)
    if(X11_FOUND)
        include_directories(${X11_INCLUDE_DIR})
        list(APPEND EXTRA_LIBS ${X11_LIBRARIES})
        message(STATUS "[sb_rpg] Linux aarch64 : X11 + libcurl ${CURL_VERSION_STRING}")
    else()
        message(STATUS "[sb_rpg] Linux aarch64 : no X11 + libcurl ${CURL_VERSION_STRING}")
    endif()

elseif(IS_ANBERNIC AND UNIX AND NOT APPLE)
    # ── Anbernic handheld (Rockchip / Linux ARM64) ────────────────────────────
    # Vulkan removed: rendering goes through SDL_Renderer on Mali/OpenGLES2.
    find_package(Threads REQUIRED)
    list(APPEND EXTRA_LIBS Threads::Threads)

    find_library(MALI_LIB Mali PATHS /usr/lib /usr/local/lib)
    if(MALI_LIB)
        list(APPEND EXTRA_LIBS ${MALI_LIB})
    endif()

    find_package(OpenGLES2 QUIET)
    if(OPENGLES2_FOUND)
        include_directories(${OPENGLES2_INCLUDE_DIR})
        list(APPEND EXTRA_LIBS ${OPENGLES2_LIBRARIES})
    endif()

    message(STATUS "[sb_rpg] Anbernic     : Mali/OpenGLES2")

endif() # platform-specific libraries

# ============================================================================
# Create the executable target
# Guard against the subproject being processed more than once (CMP0002).
# ============================================================================
if(TARGET ${APP_NAME})
    message(STATUS "[sb_rpg] target '${APP_NAME}' already exists — skipping creation")
else()
if(IS_IOS)
    set(_IOS_BUNDLE_ID "com.valkyrie.${APP_NAME}")
    set(_IOS_ICON_PNG "")
    foreach(_c
        "${SBRPG_DIR}/SamuraiBabel.png"
        "${SBRPG_DIR}/resources/${APP_NAME}.png"
        "${SBRPG_DIR}/assets/icon.png"
        "${SBRPG_DIR}/icon.png")
        if(EXISTS "${_c}")
            set(_IOS_ICON_PNG "${_c}")
            break()
        endif()
    endforeach()
    if(_IOS_ICON_PNG)
        set_source_files_properties(${_IOS_ICON_PNG} PROPERTIES
            MACOSX_PACKAGE_LOCATION Resources)
    endif()

    add_executable(${APP_NAME} MACOSX_BUNDLE
        ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES} ${_IOS_ICON_PNG})

    set_target_properties(${APP_NAME} PROPERTIES
        MACOSX_BUNDLE_GUI_IDENTIFIER       "${_IOS_BUNDLE_ID}"
        MACOSX_BUNDLE_BUNDLE_NAME          "${APP_NAME}"
        MACOSX_BUNDLE_BUNDLE_VERSION       "1.0.0"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "1.0.0"
        MACOSX_BUNDLE_INFO_PLIST           "${SBRPG_DIR}/cmake/iOSInfo.plist.in"
        XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY     "1,2"
        XCODE_ATTRIBUTE_IPHONEOS_DEPLOYMENT_TARGET "18.0"
        XCODE_ATTRIBUTE_CODE_SIGN_IDENTITY         "iPhone Developer"
        XCODE_ATTRIBUTE_ENABLE_BITCODE             "NO"
        XCODE_ATTRIBUTE_ONLY_ACTIVE_ARCH           "YES")

    if(APPLE_TEAM_ID)
        set_target_properties(${APP_NAME} PROPERTIES
            XCODE_ATTRIBUTE_DEVELOPMENT_TEAM "${APPLE_TEAM_ID}")
    endif()

elseif(IS_ANDROID)
    add_library(${APP_NAME} SHARED
        ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES})
    set(_JNILIB_DIR
        "${SBRPG_DIR}/android/app/src/main/jniLibs/${ANDROID_ABI}")
    set_target_properties(${APP_NAME} PROPERTIES
        LIBRARY_OUTPUT_DIRECTORY "${_JNILIB_DIR}"
        OUTPUT_NAME              "${APP_NAME}"
        PREFIX                   "lib")

elseif(WIN32)
    add_executable(${APP_NAME} WIN32
        ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES})

elseif(IS_MACOS AND APPLE)
    # ── macOS .app bundle with .icns icon ─────────────────────────────────────
    set(_ICNS_NAME "${APP_NAME}.icns")
    set(_ICNS_BUILT "${SBRPG_BINARY_DIR}/${_ICNS_NAME}")
    set(_ICNS_FOUND "")

    foreach(_candidate
        "${SBRPG_DIR}/sys/posix/res/Valkyrie.icns"
        "${SBRPG_DIR}/sys/posix/res/${APP_NAME}.icns"
        "${SBRPG_DIR}/resources/${APP_NAME}.icns"
        "${SBRPG_DIR}/${APP_NAME}.icns"
        "${SBRPG_DIR}/icon.icns")
        if(EXISTS "${_candidate}")
            set(_ICNS_FOUND "${_candidate}")
            break()
        endif()
    endforeach()

    if(_ICNS_FOUND)
        configure_file("${_ICNS_FOUND}" "${_ICNS_BUILT}" COPYONLY)
    else()
        find_program(SIPS_EXECUTABLE     sips)
        find_program(ICONUTIL_EXECUTABLE iconutil)
        set(_PNG_SOURCE "")
        foreach(_candidate
            "${SBRPG_DIR}/SamuraiBabel.png"
            "${SBRPG_DIR}/resources/${APP_NAME}.png"
            "${SBRPG_DIR}/${APP_NAME}.png"
            "${SBRPG_DIR}/icon.png")
            if(EXISTS "${_candidate}")
                set(_PNG_SOURCE "${_candidate}")
                break()
            endif()
        endforeach()

        if(SIPS_EXECUTABLE AND ICONUTIL_EXECUTABLE AND _PNG_SOURCE)
            set(_ICONSET "${SBRPG_BINARY_DIR}/${APP_NAME}.iconset")
            file(MAKE_DIRECTORY "${_ICONSET}")
            foreach(_sz 16 32 128 256 512)
                math(EXPR _sz2 "${_sz} * 2")
                execute_process(COMMAND ${SIPS_EXECUTABLE}
                    -z ${_sz} ${_sz} "${_PNG_SOURCE}"
                    --out "${_ICONSET}/icon_${_sz}x${_sz}.png"
                    OUTPUT_QUIET ERROR_QUIET)
                execute_process(COMMAND ${SIPS_EXECUTABLE}
                    -z ${_sz2} ${_sz2} "${_PNG_SOURCE}"
                    --out "${_ICONSET}/icon_${_sz}x${_sz}@2x.png"
                    OUTPUT_QUIET ERROR_QUIET)
            endforeach()
            execute_process(COMMAND ${ICONUTIL_EXECUTABLE}
                -c icns "${_ICONSET}" -o "${_ICNS_BUILT}"
                RESULT_VARIABLE _ICONUTIL_RC)
            if(NOT _ICONUTIL_RC EQUAL 0)
                message(WARNING "[sb_rpg] iconutil failed — no custom icon")
                set(_ICNS_BUILT "")
            endif()
        else()
            message(WARNING "[sb_rpg] No .icns or PNG found — default icon will be used")
            set(_ICNS_BUILT "")
        endif()
    endif()

    if(_ICNS_BUILT AND EXISTS "${_ICNS_BUILT}")
        set_source_files_properties("${_ICNS_BUILT}" PROPERTIES
            MACOSX_PACKAGE_LOCATION Resources)
        set(MACOSX_BUNDLE_ICON_FILE "${_ICNS_NAME}")
    else()
        set(MACOSX_BUNDLE_ICON_FILE "")
        set(_ICNS_BUILT "")
    endif()

    set(MACOSX_BUNDLE_BUNDLE_NAME             ${APP_NAME})
    set(MACOSX_BUNDLE_BUNDLE_VERSION          1.0.0)
    set(MACOSX_BUNDLE_SHORT_VERSION_STRING    1.0.0)

    add_executable(${APP_NAME} MACOSX_BUNDLE
        ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES} ${_ICNS_BUILT})

    set_target_properties(${APP_NAME} PROPERTIES
        INSTALL_RPATH
            "@executable_path/../Frameworks;@loader_path/../Frameworks"
        BUILD_WITH_INSTALL_RPATH TRUE)

    add_custom_command(TARGET ${APP_NAME} POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Frameworks"
        COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Resources")

    if(EXISTS "${SBRPG_DIR}/SamuraiBabel.png")
        add_custom_command(TARGET ${APP_NAME} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${SBRPG_DIR}/SamuraiBabel.png"
                "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Resources/")
    endif()

    # SDL2_ttf bundle
    find_program(BREW_EXECUTABLE brew)
    set(_SDL2_TTF_PREFIX "")
    if(BREW_EXECUTABLE)
        execute_process(
            COMMAND ${BREW_EXECUTABLE} --prefix sdl2_ttf
            OUTPUT_VARIABLE _SDL2_TTF_PREFIX
            OUTPUT_STRIP_TRAILING_WHITESPACE
            ERROR_QUIET RESULT_VARIABLE _BREW_RC)
        if(NOT _BREW_RC EQUAL 0 OR NOT _SDL2_TTF_PREFIX)
            execute_process(COMMAND ${BREW_EXECUTABLE} install sdl2_ttf)
            execute_process(
                COMMAND ${BREW_EXECUTABLE} --prefix sdl2_ttf
                OUTPUT_VARIABLE _SDL2_TTF_PREFIX
                OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
        endif()
    else()
        foreach(_p "/opt/homebrew/opt/sdl2_ttf" "/usr/local/opt/sdl2_ttf")
            if(EXISTS "${_p}")
                set(_SDL2_TTF_PREFIX "${_p}")
                break()
            endif()
        endforeach()
    endif()

    if(NOT _SDL2_TTF_PREFIX)
        message(FATAL_ERROR "[sb_rpg] SDL2_ttf not found. Run: brew install sdl2_ttf")
    endif()

    set(_TTF_FRAMEWORK "${_SDL2_TTF_PREFIX}/lib/SDL2_ttf.framework")
    set(_TTF_DYLIB     "${_SDL2_TTF_PREFIX}/lib/libSDL2_ttf.dylib")

    if(EXISTS "${_TTF_FRAMEWORK}")
        add_custom_command(TARGET ${APP_NAME} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${_TTF_FRAMEWORK}"
                "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Frameworks/SDL2_ttf.framework"
            COMMAND install_name_tool -id
                "@rpath/SDL2_ttf.framework/Versions/A/SDL2_ttf"
                "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Frameworks/SDL2_ttf.framework/Versions/A/SDL2_ttf"
            COMMAND install_name_tool -change
                "${_TTF_FRAMEWORK}/Versions/A/SDL2_ttf"
                "@rpath/SDL2_ttf.framework/Versions/A/SDL2_ttf"
                "$<TARGET_FILE:${APP_NAME}>")
    elseif(EXISTS "${_TTF_DYLIB}")
        get_filename_component(_TTF_DYLIB_REAL "${_TTF_DYLIB}" REALPATH)
        add_custom_command(TARGET ${APP_NAME} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${_TTF_DYLIB_REAL}"
                "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Frameworks/libSDL2_ttf.dylib"
            COMMAND install_name_tool -id
                "@rpath/libSDL2_ttf.dylib"
                "$<TARGET_BUNDLE_CONTENT_DIR:${APP_NAME}>/Frameworks/libSDL2_ttf.dylib"
            COMMAND install_name_tool -change
                "${_TTF_DYLIB}" "@rpath/libSDL2_ttf.dylib"
                "$<TARGET_FILE:${APP_NAME}>"
            COMMAND install_name_tool -change
                "${_TTF_DYLIB_REAL}" "@rpath/libSDL2_ttf.dylib"
                "$<TARGET_FILE:${APP_NAME}>")
    else()
        message(FATAL_ERROR
            "[sb_rpg] SDL2_ttf found at ${_SDL2_TTF_PREFIX} but lib missing.\n"
            "Run: brew reinstall sdl2_ttf")
    endif()

    add_custom_command(TARGET ${APP_NAME} POST_BUILD
        COMMAND codesign --force --sign -
            "$<TARGET_BUNDLE_DIR:${APP_NAME}>" 2>/dev/null || true)

elseif(IS_ANBERNIC AND UNIX AND NOT APPLE)
    add_executable(${APP_NAME} ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES})
    set_target_properties(${APP_NAME} PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${SBRPG_BINARY_DIR}/ports")
    install(TARGETS ${APP_NAME} RUNTIME DESTINATION /roms/ports)
    file(WRITE "${SBRPG_BINARY_DIR}/ports/${APP_NAME}.sh"
        "#!/bin/bash\ncd \"$(dirname \"$0\")\"\n./${APP_NAME}\n")
    install(FILES "${SBRPG_BINARY_DIR}/ports/${APP_NAME}.sh"
        DESTINATION /roms/ports
        PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE
                    GROUP_READ GROUP_EXECUTE
                    WORLD_READ WORLD_EXECUTE)

elseif(IS_LINUX_AMD64 AND UNIX AND NOT APPLE)
    add_executable(${APP_NAME} ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES})

elseif(IS_LINUX_ARM64 AND UNIX AND NOT APPLE)
    add_executable(${APP_NAME} ${VALKYRIE_SOURCES} ${VALKYRIE_INCLUDES})
endif()

endif() # NOT TARGET guard

# ============================================================================
# Link libraries
# ============================================================================
target_link_libraries(${APP_NAME} PRIVATE ${EXTRA_LIBS})

# ── Exclude Guix paths from the linker ────────────────────────────────────────
# CMAKE_IGNORE_PATH only affects find_* commands, NOT the linker.
# When Guix Qt6 libs are on LD_LIBRARY_PATH the linker can still pull in
# ~/.guix-profile/lib/libQt6DBus.so.6 etc., causing undefined Qt symbol errors.
# We pass -rpath-link to force the linker to prefer /usr/lib over Guix paths,
# and -L with the system Qt6 lib dir so it is searched first.
if(UNIX AND NOT APPLE)
    # Detect the system Qt6 lib dir from the Qt6_DIR cache variable
    if(Qt6_DIR)
        # Qt6_DIR is e.g. /usr/lib/x86_64-linux-gnu/cmake/Qt6 — go up two levels
        get_filename_component(_SYS_QT6_LIB "${Qt6_DIR}/../.." ABSOLUTE)
    else()
        set(_SYS_QT6_LIB "/usr/lib/x86_64-linux-gnu")
    endif()

    target_link_options(${APP_NAME} PRIVATE
        # Tell the linker to search system Qt6 libs BEFORE anything else
        "-L${_SYS_QT6_LIB}"
        # rpath-link: at link time resolve transitive deps from system path only
        "-Wl,-rpath-link,${_SYS_QT6_LIB}"
        # Set the runtime library search path to system dirs, explicitly
        # excluding Guix.  Users who need Guix at runtime can override with
        # LD_LIBRARY_PATH after removing ~/.guix-profile/lib from it.
        "-Wl,-rpath,/usr/lib/x86_64-linux-gnu:/usr/lib:/lib"
    )
    message(STATUS "[sb_rpg] Linker: system Qt6 lib dir = ${_SYS_QT6_LIB}")
endif()

# Qt6 — AUTOMOC/AUTORCC/AUTOUIC set per-target only, NOT globally.
# Global CMAKE_AUTOMOC leaks into the parent project and other subprojects,
# causing "AUTOGEN: No valid Qt version found for target Engine" warnings.
if(QT6_ENABLED)
    set_target_properties(${APP_NAME} PROPERTIES
        AUTOMOC ON
        AUTORCC ON
        AUTOUIC ON)
    target_link_libraries(${APP_NAME} PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets)
endif()

if(KCC_FOUND AND TARGET KCC::Runtime)
    target_link_libraries(${APP_NAME} PRIVATE KCC::Runtime)
endif()

if(KCC_FOUND AND KCC_INCLUDE_DIR)
    target_include_directories(${APP_NAME} PRIVATE ${KCC_INCLUDE_DIR})
endif()

# ============================================================================
# Tools
# ============================================================================
if(BUILD_TOOLS AND QT6_ENABLED AND BUILD_TOOL_DEBUGGER)
    if(EXISTS "${SBRPG_DIR}/tools/debugger/CMakeLists.txt")
        add_subdirectory("${SBRPG_DIR}/tools/debugger")
    else()
        message(WARNING "[sb_rpg] tools/debugger/CMakeLists.txt not found — skipping")
    endif()
endif()

# Qt6 cross-compile installer GUI — a standalone tool with its own
# CMakeLists.txt (separate project()), pulled in here as a subdirectory.
# An explicit binary dir is required because the source path is outside the
# current build tree layout.
if(BUILD_TOOLS AND QT6_ENABLED AND BUILD_TOOL_INSTALLER)
    if(EXISTS "${SBRPG_DIR}/tools/qt6-installer-gui/CMakeLists.txt")
        add_subdirectory(
            "${SBRPG_DIR}/tools/qt6-installer-gui"
            "${SBRPG_BINARY_DIR}/tools/qt6-installer-gui")
        message(STATUS "[sb_rpg] Tool: Qt6 installer GUI enabled")
    else()
        message(WARNING
            "[sb_rpg] qt6-installer-gui/CMakeLists.txt not found — skipping. "
            "Expected: ${SBRPG_DIR}/qt6-installer-gui/CMakeLists.txt")
    endif()
endif()

# ============================================================================
# .deb package (Debian 12+ / Bookworm only)
# ============================================================================
# Usage:
#   cmake -DBUILD_DEB=ON ..
#   cmake --build .
#   cpack -G DEB
# The resulting file is placed in the build directory.
# ─────────────────────────────────────────────────────────────────────────────
if(BUILD_DEB)
    if(NOT IS_DEBIAN_12_PLUS)
        message(WARNING
            "[sb_rpg] BUILD_DEB=ON but Debian 12+ was not detected.\n"
            "  IS_DEBIAN=${IS_DEBIAN}  version=${DEBIAN_VERSION}\n"
            "  .deb generation skipped.")
    else()
        # Map CMake arch name → Debian architecture string
        if(ARCH_NAME STREQUAL "x86_64")
            set(_DEB_ARCH "amd64")
        elseif(ARCH_NAME STREQUAL "arm64")
            set(_DEB_ARCH "arm64")
        else()
            set(_DEB_ARCH "${ARCH_NAME}")
        endif()

        set(CPACK_GENERATOR                        "DEB")
        set(CPACK_PACKAGE_NAME                     "${APP_NAME}")
        set(CPACK_PACKAGE_VERSION                  "1.0.0")
        set(CPACK_PACKAGE_DESCRIPTION_SUMMARY      "Valkyrie — RingsCE RPG Engine")
        set(CPACK_DEBIAN_PACKAGE_ARCHITECTURE      "${_DEB_ARCH}")
        set(CPACK_DEBIAN_PACKAGE_MAINTAINER        "RingsCE <dev@ringsce.com>")
        set(CPACK_DEBIAN_PACKAGE_SECTION           "games")
        set(CPACK_DEBIAN_PACKAGE_PRIORITY          "optional")
        set(CPACK_DEBIAN_PACKAGE_DEPENDS
            "libsdl2-2.0-0 (>= 2.0.0), libx11-6")
        if(QT6_ENABLED)
            string(APPEND CPACK_DEBIAN_PACKAGE_DEPENDS
                ", libqt6core6t64 | libqt6core6, libqt6gui6, libqt6widgets6t64 | libqt6widgets6")
        endif()
        set(CPACK_PACKAGE_FILE_NAME
            "${APP_NAME}-${CPACK_PACKAGE_VERSION}-debian${DEBIAN_VERSION}-${_DEB_ARCH}")
        set(CPACK_PACKAGING_INSTALL_PREFIX  "/usr")
        set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS  ON)   # auto-detect remaining deps

        install(TARGETS ${APP_NAME}
            RUNTIME DESTINATION bin)

        include(CPack)

        message(STATUS "[sb_rpg] .deb  name    : ${CPACK_PACKAGE_FILE_NAME}.deb")
        message(STATUS "[sb_rpg] .deb  arch    : ${_DEB_ARCH}")
        message(STATUS "[sb_rpg] .deb  depends : ${CPACK_DEBIAN_PACKAGE_DEPENDS}")
        message(STATUS "[sb_rpg] .deb  build   : cmake --build . && cpack -G DEB")
    endif()
endif()

# ============================================================================
# Dear ImGui  (debug / editor overlay)
# ============================================================================
# ImGui has no install/package model — it is vendored. Add it as a submodule:
#   git submodule add https://github.com/ocornut/imgui.git sb_rpg/vendor/imgui
#
# It is compiled into a small STATIC library that ${APP_NAME} links against.
# The renderer backend is a cache variable, NOT hardcoded, because this engine
# can render through more than one graphics API across platforms.
# Pick the one that matches what SDLWidget actually renders with:
#   cmake -DIMGUI_RENDERER=sdlrenderer2 ..   # SDL_Renderer 2D  (default — what
#                                            #   the shipped SDLWidget uses)
#   cmake -DIMGUI_RENDERER=opengl3      ..   # SDL + OpenGL / OpenGL ES
# Disable entirely with -DUSE_IMGUI=OFF.
# ─────────────────────────────────────────────────────────────────────────────
option(USE_IMGUI "Build the Dear ImGui debug overlay" ON)

set(IMGUI_RENDERER "sdlrenderer2" CACHE STRING
    "ImGui renderer backend: opengl3 | sdlrenderer2")
set_property(CACHE IMGUI_RENDERER PROPERTY STRINGS opengl3 sdlrenderer2)

# Use SBRPG_DIR (= CMAKE_CURRENT_SOURCE_DIR) — see header note, NOT CMAKE_SOURCE_DIR
set(IMGUI_DIR "${SBRPG_DIR}/vendor/imgui")
set(_IMGUI_SUMMARY "OFF")

if(USE_IMGUI AND NOT EXISTS "${IMGUI_DIR}/imgui.cpp")
    message(WARNING
        "[sb_rpg] USE_IMGUI=ON but ${IMGUI_DIR} is empty.\n"
        "  Run: git submodule update --init sb_rpg/vendor/imgui\n"
        "  Continuing without ImGui.")
    set(USE_IMGUI OFF)
endif()

if(USE_IMGUI)
    # ── SDL platform backend — match the SDL version this build settled on ───
    if(USE_SDL3)
        set(_IMGUI_PLATFORM_BACKEND "imgui_impl_sdl3")
    else()
        set(_IMGUI_PLATFORM_BACKEND "imgui_impl_sdl2")
    endif()

    # ── Renderer backend — selected via the IMGUI_RENDERER cache variable ────
    if(IMGUI_RENDERER STREQUAL "sdlrenderer2")
        set(_IMGUI_RENDER_BACKEND "imgui_impl_sdlrenderer2")
    elseif(IMGUI_RENDERER STREQUAL "opengl3")
        set(_IMGUI_RENDER_BACKEND "imgui_impl_opengl3")
    else()
        message(FATAL_ERROR
            "[sb_rpg] IMGUI_RENDERER='${IMGUI_RENDERER}' is not supported.\n"
            "Valid values: sdlrenderer2 | opengl3\n"
            "(The Vulkan backend was removed — this engine has no Vulkan code.)")
    endif()

    set(_IMGUI_BACKEND_SRC
        "${IMGUI_DIR}/backends/${_IMGUI_PLATFORM_BACKEND}.cpp"
        "${IMGUI_DIR}/backends/${_IMGUI_RENDER_BACKEND}.cpp")

    # Engine-side glue: ImGuiLayer is pure SDL + ImGui (no Qt), so it is
    # compiled into the imgui library itself. SDLWidget links imgui and picks
    # up ImGuiLayer.h transitively via the PUBLIC include dir below.
    # This MUST exist when USE_IMGUI is ON: SDLWidget.cpp references ImGuiLayer
    # unconditionally under #ifdef USE_IMGUI, so a missing .cpp would compile
    # but fail at link time with "Undefined symbols ... ImGuiLayer::...".
    set(_IMGUI_GLUE_SRC "${SBRPG_DIR}/src/ui/ImGuiLayer.cpp")
    if(NOT EXISTS "${_IMGUI_GLUE_SRC}")
        message(FATAL_ERROR
            "[sb_rpg] USE_IMGUI=ON but the ImGuiLayer glue is missing:\n"
            "  ${_IMGUI_GLUE_SRC}\n"
            "Add src/ui/ImGuiLayer.{h,cpp} (next to src/SDLWidget.cpp), or\n"
            "configure with -DUSE_IMGUI=OFF to build without the overlay.")
    endif()
    if(NOT EXISTS "${SBRPG_DIR}/src/ui/ImGuiLayer.h")
        message(FATAL_ERROR
            "[sb_rpg] USE_IMGUI=ON but src/ui/ImGuiLayer.h is missing.")
    endif()

    foreach(_f IN LISTS _IMGUI_BACKEND_SRC)
        if(NOT EXISTS "${_f}")
            message(FATAL_ERROR
                "[sb_rpg] ImGui backend file missing:\n  ${_f}\n"
                "  Update the imgui submodule, or change -DIMGUI_RENDERER.")
        endif()
    endforeach()

    add_library(imgui STATIC
        "${IMGUI_DIR}/imgui.cpp"
        "${IMGUI_DIR}/imgui_draw.cpp"
        "${IMGUI_DIR}/imgui_tables.cpp"
        "${IMGUI_DIR}/imgui_widgets.cpp"
        "${IMGUI_DIR}/imgui_demo.cpp"
        ${_IMGUI_BACKEND_SRC}
        ${_IMGUI_GLUE_SRC})

    target_include_directories(imgui PUBLIC
        "${IMGUI_DIR}"
        "${IMGUI_DIR}/backends"
        "${SBRPG_DIR}/src/ui")

    target_compile_features(imgui PUBLIC cxx_std_17)

    # Tell ImGuiLayer.cpp which renderer backend was selected, e.g.
    # IMGUI_RENDERER=opengl3 -> IMGUI_RENDERER_OPENGL3. PUBLIC so the define
    # also reaches any engine code that includes ImGuiLayer.h.
    string(TOUPPER "${IMGUI_RENDERER}" _IMGUI_RENDERER_UC)
    target_compile_definitions(imgui PUBLIC "IMGUI_RENDERER_${_IMGUI_RENDERER_UC}")

    # ImGui's SDL backend needs SDL *headers* at compile time; SDL symbols are
    # resolved when ${APP_NAME} links its own SDL via EXTRA_LIBS. Link the SDL
    # target when one exists (it carries the include dirs); otherwise fall back
    # to the include-dir variables that find_package populated.
    if(TARGET SDL3::SDL3)
        target_link_libraries(imgui PUBLIC SDL3::SDL3)
    elseif(TARGET SDL2::SDL2)
        target_link_libraries(imgui PUBLIC SDL2::SDL2)
    elseif(TARGET SDL2-static)
        target_link_libraries(imgui PUBLIC SDL2-static)
    else()
        target_include_directories(imgui PRIVATE
            ${SDL2_INCLUDE_DIRS} ${SDL3_INCLUDE_DIRS})
    endif()

    # ${APP_NAME} is guaranteed to exist by here (created per-platform above)
    target_link_libraries(${APP_NAME} PRIVATE imgui)
    target_compile_definitions(${APP_NAME} PRIVATE USE_IMGUI)

    set(_IMGUI_SUMMARY "${_IMGUI_PLATFORM_BACKEND} + ${_IMGUI_RENDER_BACKEND}")
    message(STATUS "[sb_rpg] ImGui enabled — ${_IMGUI_SUMMARY}")
endif()

# ============================================================================
# Summary
# ============================================================================
message(STATUS "")
message(STATUS "[sb_rpg] ─────────────────────────────────────────")
message(STATUS "[sb_rpg]  Target   : ${APP_NAME}")
message(STATUS "[sb_rpg]  Platform : ${CMAKE_SYSTEM_NAME}  ${ARCH_NAME}")
message(STATUS "[sb_rpg]  Qt6      : ${QT6_ENABLED}")
message(STATUS "[sb_rpg]  SDL      : ${USE_SDL3}")
# Platform breakdown
if(IS_IOS)
    message(STATUS "[sb_rpg]  OS       : iOS  arm64")
elseif(IS_MACOS AND APPLE)
    message(STATUS "[sb_rpg]  OS       : macOS  ${ARCH_NAME}")
elseif(IS_ANDROID)
    message(STATUS "[sb_rpg]  OS       : Android  ${ANDROID_ABI}")
elseif(WIN32)
    message(STATUS "[sb_rpg]  OS       : ${_WIN_NAME}  (${CMAKE_SYSTEM_VERSION})")
elseif(IS_LINUX_AMD64 AND UNIX AND NOT APPLE)
    message(STATUS "[sb_rpg]  OS       : Linux  x86_64 (AMD64)")
elseif(IS_LINUX_ARM64 AND UNIX AND NOT APPLE)
    message(STATUS "[sb_rpg]  OS       : Linux  aarch64 (ARM64)")
elseif(IS_ANBERNIC AND UNIX AND NOT APPLE)
    message(STATUS "[sb_rpg]  OS       : Anbernic  (Linux ARM64 / Rockchip)")
endif()
# Apple Metal
if(IS_MACOS OR IS_IOS)
    if(METAL_FRAMEWORK)
        message(STATUS "[sb_rpg]  Metal    : ${METAL_FRAMEWORK}")
    else()
        message(STATUS "[sb_rpg]  Metal    : NOT FOUND")
    endif()
endif()
# Debian / .deb
if(IS_DEBIAN)
    message(STATUS "[sb_rpg]  Debian   : ${DEBIAN_VERSION}  (12+=${IS_DEBIAN_12_PLUS})")
    if(BUILD_DEB AND IS_DEBIAN_12_PLUS)
        message(STATUS "[sb_rpg]  .deb     : ${CPACK_PACKAGE_FILE_NAME}.deb")
    elseif(BUILD_DEB)
        message(STATUS "[sb_rpg]  .deb     : skipped (need Debian 12+)")
    else()
        message(STATUS "[sb_rpg]  .deb     : OFF  (enable with -DBUILD_DEB=ON)")
    endif()
endif()

message(STATUS "[sb_rpg]  ImGui    : ${_IMGUI_SUMMARY}")
message(STATUS "[sb_rpg]  Tools    : ${BUILD_TOOLS}")
if(BUILD_TOOLS)
    message(STATUS "[sb_rpg]   - debugger  : ${BUILD_TOOL_DEBUGGER}")
    message(STATUS "[sb_rpg]   - installer : ${BUILD_TOOL_INSTALLER}")
endif()
message(STATUS "[sb_rpg] ─────────────────────────────────────────")
message(STATUS "")