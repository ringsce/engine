# =============================================================================
# FindSDL2.cmake  —  Valkyrie Engine
#
# Platforms
# ─────────
#   macOS     Homebrew (ARM64 + Intel), framework, dylib, or pkg-config
#   iOS 18+   XCFramework slice, pre-built static lib, or FetchContent
#   tvOS 18+  XCFramework slice, pre-built static lib, or FetchContent
#   Android   Pre-built .a (NDK), or FetchContent
#   Linux     System packages, pkg-config, or manual search
#   Windows   vcpkg, manual SDL2 SDK, or FetchContent
#
# Imported targets
# ────────────────
#   SDL2::SDL2        main SDL2 library (always created)
#   SDL2::SDL2main    entry-point shim  (macOS / Windows / Linux)
#
# Result variables
# ────────────────
#   SDL2_FOUND
#   SDL2_INCLUDE_DIRS
#   SDL2_LIBRARIES
#   SDL2_VERSION        (when detectable)
#   SDL2_PLATFORM       "macOS" | "iOS" | "tvOS" | "Android" | "Linux" | "Windows"
#
# Hints  (set before find_package)
# ─────
#   SDL2_ROOT           explicit install prefix (all platforms)
#   SDL2_IOS_DIR        pre-built iOS tree root
#   SDL2_TVOS_DIR       pre-built tvOS tree root
#   SDL2_ANDROID_DIR    pre-built Android tree root  (<ABI> sub-dirs expected)
#   APPLE_BREW_ARM64    override Homebrew prefix for ARM64  (default /opt/homebrew)
#   APPLE_BREW_INTEL    override Homebrew prefix for Intel  (default /usr/local)
# =============================================================================

cmake_minimum_required(VERSION 3.16)
include(FindPackageHandleStandardArgs)

# ── Guard against re-entry ────────────────────────────────────────────────────
if(_FindSDL2_included)
    return()
endif()
set(_FindSDL2_included TRUE)

# ── SDL2 release fetched by FetchContent ──────────────────────────────────────
set(_SDL2_FETCH_TAG "release-2.30.3")

# =============================================================================
# Internal helpers
# =============================================================================

# Create SDL2::SDL2 imported target
function(_sdl2_make_target _lib _inc _type)
    if(TARGET SDL2::SDL2)
        return()
    endif()
    add_library(SDL2::SDL2 ${_type} IMPORTED GLOBAL)
    set_target_properties(SDL2::SDL2 PROPERTIES
            IMPORTED_LOCATION             "${_lib}"
            INTERFACE_INCLUDE_DIRECTORIES "${_inc}"
    )
endfunction()

# Attach Apple system frameworks to SDL2::SDL2 as interface deps
function(_sdl2_link_apple_frameworks)
    foreach(_fwk ${ARGN})
        find_library(_fwk_${_fwk} ${_fwk} REQUIRED)
        if(TARGET SDL2::SDL2 AND _fwk_${_fwk})
            set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                    INTERFACE_LINK_LIBRARIES "${_fwk_${_fwk}}")
        endif()
        mark_as_advanced(_fwk_${_fwk})
    endforeach()
endfunction()

# FetchContent SDL2 static build (iOS / tvOS / Android shared helper)
macro(_sdl2_fetch_static _platform_label)
    message(STATUS "SDL2 (${_platform_label}): no pre-built lib — fetching source (${_SDL2_FETCH_TAG})")
    include(FetchContent)
    FetchContent_Declare(_sdl2_src
            GIT_REPOSITORY https://github.com/libsdl-org/SDL.git
            GIT_TAG        ${_SDL2_FETCH_TAG}
            GIT_SHALLOW    TRUE
    )
    set(SDL_SHARED OFF CACHE BOOL "" FORCE)
    set(SDL_STATIC ON  CACHE BOOL "" FORCE)
    set(SDL_TEST   OFF CACHE BOOL "" FORCE)
    FetchContent_MakeAvailable(_sdl2_src)
    set(SDL2_INCLUDE_DIRS "${_sdl2_src_SOURCE_DIR}/include" PARENT_SCOPE)
    set(SDL2_LIBRARIES    SDL2-static                       PARENT_SCOPE)
    if(NOT TARGET SDL2::SDL2)
        add_library(SDL2::SDL2 ALIAS SDL2-static)
    endif()
endmacro()

# Probe an XCFramework for a given platform slice (e.g. "ios-arm64", "tvos-arm64")
# Sets _out_lib and _out_inc in the caller's scope, or leaves them empty.
function(_sdl2_probe_xcframework _xcf_dir _slice _out_lib _out_inc)
    set(_lib "${_xcf_dir}/${_slice}/libSDL2.a")
    set(_fw  "${_xcf_dir}/${_slice}/SDL2.framework")
    set(_hdr "${_fw}/Headers")
    if(EXISTS "${_lib}" AND EXISTS "${_hdr}")
        set(${_out_lib} "${_lib}" PARENT_SCOPE)
        set(${_out_inc} "${_hdr}" PARENT_SCOPE)
    else()
        set(${_out_lib} "" PARENT_SCOPE)
        set(${_out_inc} "" PARENT_SCOPE)
    endif()
endfunction()

# =============================================================================
# ── Homebrew detection helper  (macOS / host tools) ──────────────────────────
# Populates:
#   _SDL2_BREW_PREFIX   — Homebrew SDL2 cellar prefix (or empty)
#   _SDL2_BREW_INC      — include dir
#   _SDL2_BREW_LIB      — library path (dylib or .a)
#   _SDL2_BREW_CMAKE    — SDL2Config.cmake path (or empty)
# =============================================================================
macro(_sdl2_detect_homebrew)
    set(_SDL2_BREW_PREFIX "")
    set(_SDL2_BREW_INC    "")
    set(_SDL2_BREW_LIB    "")
    set(_SDL2_BREW_CMAKE  "")

    # Canonical Homebrew root locations (ARM64 first, then Intel fallback)
    if(NOT APPLE_BREW_ARM64)
        set(APPLE_BREW_ARM64 "/opt/homebrew")
    endif()
    if(NOT APPLE_BREW_INTEL)
        set(APPLE_BREW_INTEL "/usr/local")
    endif()

    find_program(_BREW_EXE brew
            PATHS "${APPLE_BREW_ARM64}/bin" "${APPLE_BREW_INTEL}/bin"
            NO_DEFAULT_PATH
    )
    if(NOT _BREW_EXE)
        find_program(_BREW_EXE brew)          # system PATH fallback
    endif()

    if(_BREW_EXE)
        # Ask brew for the exact cellar prefix of sdl2
        execute_process(
                COMMAND         "${_BREW_EXE}" --prefix sdl2
                OUTPUT_VARIABLE _SDL2_BREW_PREFIX
                OUTPUT_STRIP_TRAILING_WHITESPACE
                ERROR_QUIET
                RESULT_VARIABLE _brew_rc
        )
        if(NOT _brew_rc EQUAL 0 OR NOT _SDL2_BREW_PREFIX)
            # sdl2 not installed — auto-install
            message(STATUS "FindSDL2: sdl2 not installed — running: brew install sdl2")
            execute_process(
                    COMMAND         "${_BREW_EXE}" install sdl2
                    RESULT_VARIABLE _brew_install_rc
            )
            if(_brew_install_rc EQUAL 0)
                execute_process(
                        COMMAND         "${_BREW_EXE}" --prefix sdl2
                        OUTPUT_VARIABLE _SDL2_BREW_PREFIX
                        OUTPUT_STRIP_TRAILING_WHITESPACE
                        ERROR_QUIET
                )
            endif()
        endif()

        if(_SDL2_BREW_PREFIX)
            message(STATUS "FindSDL2: Homebrew SDL2 prefix → ${_SDL2_BREW_PREFIX}")

            # Include directory
            if(EXISTS "${_SDL2_BREW_PREFIX}/include/SDL2/SDL.h")
                set(_SDL2_BREW_INC "${_SDL2_BREW_PREFIX}/include/SDL2")
            elseif(EXISTS "${_SDL2_BREW_PREFIX}/include/SDL2")
                set(_SDL2_BREW_INC "${_SDL2_BREW_PREFIX}/include")
            endif()

            # Library — prefer .dylib over static
            foreach(_lname
                    "${_SDL2_BREW_PREFIX}/lib/libSDL2.dylib"
                    "${_SDL2_BREW_PREFIX}/lib/libSDL2-2.0.dylib"
                    "${_SDL2_BREW_PREFIX}/lib/libSDL2.a")
                if(EXISTS "${_lname}")
                    set(_SDL2_BREW_LIB "${_lname}")
                    break()
                endif()
            endforeach()

            # CMake config package (modern Homebrew bottles ship this)
            foreach(_cfg
                    "${_SDL2_BREW_PREFIX}/lib/cmake/SDL2/SDL2Config.cmake"
                    "${_SDL2_BREW_PREFIX}/lib/cmake/SDL2/sdl2-config.cmake"
                    "${_SDL2_BREW_PREFIX}/cmake/SDL2Config.cmake")
                if(EXISTS "${_cfg}")
                    set(_SDL2_BREW_CMAKE "${_cfg}")
                    break()
                endif()
            endforeach()
        endif()
    else()
        # brew not found — probe canonical paths directly
        foreach(_pfx "${APPLE_BREW_ARM64}/opt/sdl2" "${APPLE_BREW_INTEL}/opt/sdl2")
            if(EXISTS "${_pfx}/include/SDL2/SDL.h")
                set(_SDL2_BREW_PREFIX "${_pfx}")
                set(_SDL2_BREW_INC    "${_pfx}/include/SDL2")
                foreach(_lname
                        "${_pfx}/lib/libSDL2.dylib"
                        "${_pfx}/lib/libSDL2.a")
                    if(EXISTS "${_lname}")
                        set(_SDL2_BREW_LIB "${_lname}")
                        break()
                    endif()
                endforeach()
                message(STATUS "FindSDL2: Homebrew SDL2 (no brew exe) → ${_SDL2_BREW_PREFIX}")
                break()
            endif()
        endforeach()
    endif()
endmacro()

# =============================================================================
# ── iOS 18+ ──────────────────────────────────────────────────────────────────
# =============================================================================
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(SDL2_PLATFORM "iOS")
    message(STATUS "FindSDL2: platform = iOS 18+")

    # XCFramework candidates
    set(_xcf_candidates
            "${SDL2_IOS_DIR}/SDL2.xcframework"
            "${SDL2_ROOT}/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/lib/ios/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2.xcframework"
    )

    # Plain static lib candidates
    set(_ios_lib_paths
            "${SDL2_IOS_DIR}"
            "${SDL2_ROOT}/lib/ios"
            "${CMAKE_SOURCE_DIR}/lib/ios"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/lib/ios"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/lib/ios"
    )

    set(_found_lib "")
    set(_found_inc "")

    # 1. XCFramework — device slice (ios-arm64)
    foreach(_xcf ${_xcf_candidates})
        if(EXISTS "${_xcf}")
            _sdl2_probe_xcframework("${_xcf}" "ios-arm64" _found_lib _found_inc)
            if(_found_lib)
                message(STATUS "FindSDL2 (iOS): XCFramework ios-arm64 → ${_xcf}")
                break()
            endif()
            # Some XCFrameworks use ios-arm64-simulator etc.; also try bare arm64
            _sdl2_probe_xcframework("${_xcf}" "ios-arm64_arm64" _found_lib _found_inc)
            if(_found_lib)
                break()
            endif()
        endif()
    endforeach()

    # 2. Plain .a / .framework in search paths
    if(NOT _found_lib)
        find_path(_ios_inc SDL.h
                PATH_SUFFIXES SDL2
                PATHS ${_ios_lib_paths}
                "${CMAKE_SOURCE_DIR}/third_party/SDL2/include"
                "${SDL2_ROOT}/include"
                NO_DEFAULT_PATH
        )
        find_library(_ios_lib
                NAMES SDL2 libSDL2 SDL2-static libSDL2-static
                PATHS ${_ios_lib_paths}
                NO_DEFAULT_PATH
        )
        if(_ios_inc AND _ios_lib)
            set(_found_lib "${_ios_lib}")
            set(_found_inc "${_ios_inc}")
            message(STATUS "FindSDL2 (iOS): static lib → ${_ios_lib}")
        endif()
    endif()

    # 3. FetchContent fallback
    if(_found_lib)
        set(SDL2_INCLUDE_DIRS "${_found_inc}")
        set(SDL2_LIBRARIES    "${_found_lib}")
        _sdl2_make_target("${_found_lib}" "${_found_inc}" STATIC)
    else()
        _sdl2_fetch_static("iOS")
    endif()

    # Required iOS system frameworks
    _sdl2_link_apple_frameworks(
            UIKit Foundation AVFoundation AudioToolbox CoreAudio
            CoreHaptics GameController QuartzCore Metal CoreMotion
    )

    set(SDL2_FOUND TRUE)
    find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
    return()
endif()

# =============================================================================
# ── tvOS 18+ ─────────────────────────────────────────────────────────────────
# =============================================================================
if(CMAKE_SYSTEM_NAME STREQUAL "tvOS")
    set(SDL2_PLATFORM "tvOS")
    message(STATUS "FindSDL2: platform = tvOS 18+")

    set(_xcf_candidates
            "${SDL2_TVOS_DIR}/SDL2.xcframework"
            "${SDL2_ROOT}/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/lib/tvos/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2.xcframework"
    )

    set(_tvos_lib_paths
            "${SDL2_TVOS_DIR}"
            "${SDL2_ROOT}/lib/tvos"
            "${CMAKE_SOURCE_DIR}/lib/tvos"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/lib/tvos"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/lib/tvos"
    )

    set(_found_lib "")
    set(_found_inc "")

    # 1. XCFramework — tvOS device slice
    foreach(_xcf ${_xcf_candidates})
        if(EXISTS "${_xcf}")
            # Primary slice name
            _sdl2_probe_xcframework("${_xcf}" "tvos-arm64" _found_lib _found_inc)
            if(_found_lib)
                message(STATUS "FindSDL2 (tvOS): XCFramework tvos-arm64 → ${_xcf}")
                break()
            endif()
            # Alternate naming convention
            _sdl2_probe_xcframework("${_xcf}" "appletvos-arm64" _found_lib _found_inc)
            if(_found_lib)
                message(STATUS "FindSDL2 (tvOS): XCFramework appletvos-arm64 → ${_xcf}")
                break()
            endif()
        endif()
    endforeach()

    # 2. Plain .a
    if(NOT _found_lib)
        find_path(_tvos_inc SDL.h
                PATH_SUFFIXES SDL2
                PATHS ${_tvos_lib_paths}
                "${CMAKE_SOURCE_DIR}/third_party/SDL2/include"
                "${SDL2_ROOT}/include"
                NO_DEFAULT_PATH
        )
        find_library(_tvos_lib
                NAMES SDL2 libSDL2 SDL2-static libSDL2-static
                PATHS ${_tvos_lib_paths}
                NO_DEFAULT_PATH
        )
        if(_tvos_inc AND _tvos_lib)
            set(_found_lib "${_tvos_lib}")
            set(_found_inc "${_tvos_inc}")
            message(STATUS "FindSDL2 (tvOS): static lib → ${_tvos_lib}")
        endif()
    endif()

    # 3. FetchContent fallback
    if(_found_lib)
        set(SDL2_INCLUDE_DIRS "${_found_inc}")
        set(SDL2_LIBRARIES    "${_found_lib}")
        _sdl2_make_target("${_found_lib}" "${_found_inc}" STATIC)
    else()
        _sdl2_fetch_static("tvOS")
    endif()

    # tvOS system frameworks
    # Note: UIKit is available on tvOS. No CoreTelephony / CoreLocation.
    # CoreHaptics available tvOS 14+, so yes for tvOS 18+.
    # GameController is the primary input method on tvOS.
    _sdl2_link_apple_frameworks(
            UIKit Foundation AVFoundation AudioToolbox CoreAudio
            CoreHaptics GameController QuartzCore Metal
    )

    # tvOS-specific: no touch screen, so disable haptic/touch APIs
    if(TARGET SDL2::SDL2)
        set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                INTERFACE_COMPILE_DEFINITIONS
                SDL_IPHONE_KEYBOARD=0
        )
    endif()

    set(SDL2_FOUND TRUE)
    find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
    return()
endif()

# =============================================================================
# ── Android 18+ ──────────────────────────────────────────────────────────────
# =============================================================================
if(CMAKE_SYSTEM_NAME STREQUAL "Android")
    set(SDL2_PLATFORM "Android")
    message(STATUS "FindSDL2: platform = Android  ABI=${ANDROID_ABI}")

    set(_android_lib_paths
            "${SDL2_ANDROID_DIR}"
            "${SDL2_ANDROID_DIR}/${ANDROID_ABI}"
            "${SDL2_ROOT}/lib/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/lib/android/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/lib/android/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/lib/android/${ANDROID_ABI}"
    )

    find_path(_and_inc SDL.h
            PATH_SUFFIXES SDL2
            PATHS "${SDL2_ANDROID_DIR}/../include"
            "${SDL2_ROOT}/include"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/include"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/include"
            NO_DEFAULT_PATH
    )
    find_library(_and_lib
            NAMES SDL2 libSDL2 SDL2-static libSDL2-static
            PATHS ${_android_lib_paths}
            NO_DEFAULT_PATH
    )

    if(_and_inc AND _and_lib)
        set(SDL2_INCLUDE_DIRS "${_and_inc}")
        set(SDL2_LIBRARIES    "${_and_lib}")
        _sdl2_make_target("${_and_lib}" "${_and_inc}" STATIC)
        message(STATUS "FindSDL2 (Android/${ANDROID_ABI}): ${_and_lib}")
    else()
        _sdl2_fetch_static("Android/${ANDROID_ABI}")
    endif()

    # Required Android NDK system libraries
    foreach(_ndklib android log EGL GLESv2 OpenSLES)
        find_library(_ndk_${_ndklib} ${_ndklib})
        if(_ndk_${_ndklib} AND TARGET SDL2::SDL2)
            set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                    INTERFACE_LINK_LIBRARIES "${_ndk_${_ndklib}}")
        endif()
        mark_as_advanced(_ndk_${_ndklib})
    endforeach()

    set(SDL2_FOUND TRUE)
    find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
    return()
endif()

# =============================================================================
# ── macOS (Homebrew · framework · dylib · pkg-config · manual) ───────────────
# =============================================================================
if(APPLE)
    set(SDL2_PLATFORM "macOS")
    message(STATUS "FindSDL2: platform = macOS")

    _sdl2_detect_homebrew()

    # ── Tier 1: delegate to Homebrew's own SDL2Config.cmake ──────────────────
    if(_SDL2_BREW_CMAKE)
        message(STATUS "FindSDL2 (macOS): using Homebrew config → ${_SDL2_BREW_CMAKE}")
        # Prevent infinite recursion (our file vs brew's file)
        if(NOT "${_SDL2_BREW_CMAKE}" STREQUAL "${CMAKE_CURRENT_LIST_FILE}")
            set(SDL2_DIR "${_SDL2_BREW_PREFIX}/lib/cmake/SDL2")
            # Use include() so exported targets are available in this scope
            include("${_SDL2_BREW_CMAKE}" OPTIONAL RESULT_VARIABLE _brew_cfg_ok)
            if(_brew_cfg_ok AND SDL2_FOUND)
                if(NOT TARGET SDL2::SDL2)
                    if(TARGET SDL2::SDL2-static)
                        add_library(SDL2::SDL2 ALIAS SDL2::SDL2-static)
                    endif()
                endif()
                return()
            endif()
        endif()
    endif()

    # ── Tier 2: direct dylib / framework from Homebrew prefix ────────────────
    if(_SDL2_BREW_LIB AND _SDL2_BREW_INC)
        message(STATUS "FindSDL2 (macOS): Homebrew direct → ${_SDL2_BREW_LIB}")
        set(SDL2_INCLUDE_DIRS "${_SDL2_BREW_INC}")
        set(SDL2_LIBRARIES    "${_SDL2_BREW_LIB}")
        _sdl2_make_target("${_SDL2_BREW_LIB}" "${_SDL2_BREW_INC}" UNKNOWN)

        # Also find SDL2main (sometimes a separate .a)
        find_library(_brew_sdl2main SDL2main
                PATHS "${_SDL2_BREW_PREFIX}/lib"
                NO_DEFAULT_PATH
        )
        if(_brew_sdl2main AND NOT TARGET SDL2::SDL2main)
            add_library(SDL2::SDL2main UNKNOWN IMPORTED GLOBAL)
            set_target_properties(SDL2::SDL2main PROPERTIES
                    IMPORTED_LOCATION "${_brew_sdl2main}")
        endif()

        set(SDL2_FOUND TRUE)
        find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
        return()
    endif()

    # ── Tier 3: SDL2.framework (non-Homebrew install) ─────────────────────────
    find_library(_fwk_sdl2 SDL2
            PATHS
            /Library/Frameworks
            ~/Library/Frameworks
            "${SDL2_ROOT}/lib"
    )
    if(_fwk_sdl2)
        set(SDL2_INCLUDE_DIRS "")   # framework embeds headers
        set(SDL2_LIBRARIES    "${_fwk_sdl2}")
        _sdl2_make_target("${_fwk_sdl2}" "" UNKNOWN)
        set(SDL2_FOUND TRUE)
        message(STATUS "FindSDL2 (macOS): SDL2.framework → ${_fwk_sdl2}")
        find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES)
        return()
    endif()
endif()

# =============================================================================
# ── Linux ─────────────────────────────────────────────────────────────────────
# =============================================================================
if(UNIX AND NOT APPLE)
    set(SDL2_PLATFORM "Linux")

    # Tier 1: pkg-config (most reliable on Linux)
    find_package(PkgConfig QUIET)
    if(PKG_CONFIG_FOUND)
        pkg_check_modules(_PKG_SDL2 QUIET sdl2)
        if(_PKG_SDL2_FOUND)
            set(SDL2_INCLUDE_DIRS "${_PKG_SDL2_INCLUDE_DIRS}")
            set(SDL2_LIBRARIES    "${_PKG_SDL2_LIBRARIES}")
            set(SDL2_VERSION      "${_PKG_SDL2_VERSION}")
            if(NOT TARGET SDL2::SDL2)
                add_library(SDL2::SDL2 INTERFACE IMPORTED GLOBAL)
                set_target_properties(SDL2::SDL2 PROPERTIES
                        INTERFACE_INCLUDE_DIRECTORIES "${_PKG_SDL2_INCLUDE_DIRS}"
                        INTERFACE_LINK_LIBRARIES      "${_PKG_SDL2_LINK_LIBRARIES}"
                        INTERFACE_COMPILE_OPTIONS     "${_PKG_SDL2_CFLAGS_OTHER}"
                )
            endif()
            set(SDL2_FOUND TRUE)
            message(STATUS "FindSDL2 (Linux pkg-config): ${SDL2_VERSION}")
            find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
            return()
        endif()
    endif()
endif()

# =============================================================================
# ── Windows ───────────────────────────────────────────────────────────────────
# =============================================================================
if(WIN32)
    set(SDL2_PLATFORM "Windows")

    # Tier 1: vcpkg (sets CMAKE_PREFIX_PATH automatically)
    find_package(SDL2 QUIET CONFIG
            PATHS "${SDL2_ROOT}/cmake" "${SDL2_ROOT}/lib/cmake/SDL2"
    )
    if(SDL2_FOUND)
        if(NOT TARGET SDL2::SDL2 AND TARGET SDL2::SDL2-static)
            add_library(SDL2::SDL2 ALIAS SDL2::SDL2-static)
        endif()
        message(STATUS "FindSDL2 (Windows vcpkg/config): ${SDL2_DIR}")
        return()
    endif()
endif()

# =============================================================================
# ── Universal desktop fallback  (manual find_path / find_library) ─────────────
# =============================================================================
find_path(SDL2_INCLUDE_DIR SDL.h
        PATH_SUFFIXES SDL2
        PATHS
        "${SDL2_ROOT}/include"
        "${_SDL2_BREW_PREFIX}/include"
        /opt/homebrew/include
        /opt/homebrew/opt/sdl2/include
        /usr/local/include
        /usr/include
        "C:/SDL2/include"
        "$ENV{PROGRAMFILES}/SDL2/include"
)

find_library(SDL2_LIBRARY
        NAMES SDL2 SDL2-static libSDL2 libSDL2-2.0 libSDL2-static
        PATHS
        "${SDL2_ROOT}/lib"
        "${_SDL2_BREW_PREFIX}/lib"
        /opt/homebrew/lib
        /opt/homebrew/opt/sdl2/lib
        /usr/local/lib
        /usr/lib
        /usr/lib/x86_64-linux-gnu
        /usr/lib/aarch64-linux-gnu
        "C:/SDL2/lib/x64"
        "$ENV{PROGRAMFILES}/SDL2/lib/x64"
)

find_library(SDL2MAIN_LIBRARY
        NAMES SDL2main
        PATHS
        "${SDL2_ROOT}/lib"
        "${_SDL2_BREW_PREFIX}/lib"
        /opt/homebrew/lib
        /opt/homebrew/opt/sdl2/lib
        /usr/local/lib
        /usr/lib
        "C:/SDL2/lib/x64"
        "$ENV{PROGRAMFILES}/SDL2/lib/x64"
)

find_package_handle_standard_args(SDL2
        REQUIRED_VARS SDL2_LIBRARY SDL2_INCLUDE_DIR
        FAIL_MESSAGE
        [=[SDL2 not found.
  macOS : brew install sdl2
  Ubuntu: sudo apt install libsdl2-dev
  Fedora: sudo dnf install SDL2-devel
  Windows: vcpkg install sdl2  OR  set SDL2_ROOT=/path/to/SDL2]=]
)

if(SDL2_FOUND)
    set(SDL2_INCLUDE_DIRS "${SDL2_INCLUDE_DIR}")
    set(SDL2_LIBRARIES    "${SDL2_LIBRARY}")
    if(SDL2MAIN_LIBRARY)
        list(PREPEND SDL2_LIBRARIES "${SDL2MAIN_LIBRARY}")
    endif()

    _sdl2_make_target("${SDL2_LIBRARY}" "${SDL2_INCLUDE_DIR}" UNKNOWN)

    if(SDL2MAIN_LIBRARY AND NOT TARGET SDL2::SDL2main)
        add_library(SDL2::SDL2main UNKNOWN IMPORTED GLOBAL)
        set_target_properties(SDL2::SDL2main PROPERTIES
                IMPORTED_LOCATION "${SDL2MAIN_LIBRARY}")
    endif()

    if(WIN32)
        set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                INTERFACE_LINK_LIBRARIES winmm imm32 version setupapi)
    endif()

    message(STATUS "FindSDL2 (manual fallback): ${SDL2_LIBRARY}")
endif()

mark_as_advanced(SDL2_INCLUDE_DIR SDL2_LIBRARY SDL2MAIN_LIBRARY)