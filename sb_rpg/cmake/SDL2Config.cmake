# =============================================================================
# SDL2Config.cmake  —  Valkyrie Engine
#
# Universal SDL2 config-package that CMake finds when you call:
#   find_package(SDL2 REQUIRED CONFIG)
#
# Handles:
#   • macOS    — Homebrew dylib/framework  (delegates to brew's own config)
#   • iOS 18+  — pre-built XCFramework / static lib, or FetchContent
#   • Android  — pre-built .a / FetchContent
#   • Linux    — system packages or pkg-config
#   • Windows  — vcpkg or manual SDL2 SDK
#
# After this runs the following are guaranteed:
#   SDL2_FOUND          TRUE
#   SDL2_INCLUDE_DIRS   path(s) to SDL2 headers
#   SDL2_LIBRARIES      link list
#   SDL2::SDL2          imported target
#   SDL2::SDL2main      imported target (where needed)
# =============================================================================

cmake_minimum_required(VERSION 3.16)

# Guard against double-inclusion
if(SDL2_CONFIG_INCLUDED)
    return()
endif()
set(SDL2_CONFIG_INCLUDED TRUE)

include(FindPackageHandleStandardArgs)

# ── Helper ────────────────────────────────────────────────────────────────────
macro(_sdl2_create_target _lib _inc _type)
    if(NOT TARGET SDL2::SDL2)
        add_library(SDL2::SDL2 ${_type} IMPORTED)
        set_target_properties(SDL2::SDL2 PROPERTIES
                IMPORTED_LOCATION             "${_lib}"
                INTERFACE_INCLUDE_DIRECTORIES "${_inc}"
        )
    endif()
endmacro()

# =============================================================================
# iOS 18+
# =============================================================================
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    message(STATUS "SDL2Config: configuring for iOS 18+")

    set(_SDL2_IOS_ROOTS
            "${SDL2_IOS_DIR}"
            "${SDL2_ROOT}/lib"
            "${CMAKE_SOURCE_DIR}/lib/ios"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/lib/ios"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/lib/ios"
    )

    # ── 1. XCFramework (modern, preferred) ───────────────────────────────────
    set(_SDL2_XCF "")
    foreach(_xc
            "${CMAKE_SOURCE_DIR}/lib/ios/SDL2.xcframework"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2.xcframework"
            "${SDL2_ROOT}/SDL2.xcframework")
        if(EXISTS "${_xc}/ios-arm64/libSDL2.a")
            set(_SDL2_XCF        "${_xc}/ios-arm64/libSDL2.a")
            set(_SDL2_XCF_INC    "${_xc}/ios-arm64/SDL2.framework/Headers")
            break()
        endif()
    endforeach()

    if(_SDL2_XCF)
        set(SDL2_INCLUDE_DIRS "${_SDL2_XCF_INC}")
        set(SDL2_LIBRARIES    "${_SDL2_XCF}")
        _sdl2_create_target("${_SDL2_XCF}" "${_SDL2_XCF_INC}" STATIC)
        message(STATUS "SDL2Config (iOS): XCFramework → ${_SDL2_XCF}")

    else()
        # ── 2. Plain static lib ───────────────────────────────────────────────
        find_path(SDL2_INCLUDE_DIR SDL.h
                PATH_SUFFIXES SDL2
                PATHS "${CMAKE_SOURCE_DIR}/third_party/SDL2/include"
                "${CMAKE_SOURCE_DIR}/vendor/SDL2/include"
                "${SDL2_ROOT}/include"
        )
        find_library(SDL2_LIB
                NAMES SDL2 SDL2-static libSDL2 libSDL2-static
                PATHS ${_SDL2_IOS_ROOTS}
        )

        if(SDL2_INCLUDE_DIR AND SDL2_LIB)
            set(SDL2_INCLUDE_DIRS "${SDL2_INCLUDE_DIR}")
            set(SDL2_LIBRARIES    "${SDL2_LIB}")
            _sdl2_create_target("${SDL2_LIB}" "${SDL2_INCLUDE_DIR}" STATIC)
            message(STATUS "SDL2Config (iOS): static lib → ${SDL2_LIB}")

        else()
            # ── 3. FetchContent (downloads & compiles SDL2 for iOS) ───────────
            message(STATUS "SDL2Config (iOS): no pre-built lib found — fetching source")
            include(FetchContent)
            FetchContent_Declare(SDL2_src
                    GIT_REPOSITORY https://github.com/libsdl-org/SDL.git
                    GIT_TAG        release-2.30.3
                    GIT_SHALLOW    TRUE
            )
            set(SDL_SHARED OFF CACHE BOOL "" FORCE)
            set(SDL_STATIC ON  CACHE BOOL "" FORCE)
            set(SDL_TEST   OFF CACHE BOOL "" FORCE)
            FetchContent_MakeAvailable(SDL2_src)

            set(SDL2_INCLUDE_DIRS "${sdl2_src_SOURCE_DIR}/include")
            set(SDL2_LIBRARIES    SDL2-static)
            if(NOT TARGET SDL2::SDL2)
                add_library(SDL2::SDL2 ALIAS SDL2-static)
            endif()
        endif()
    endif()

    # Required iOS system frameworks that SDL2 links against
    foreach(_fwk UIKit Foundation AVFoundation AudioToolbox CoreAudio
            CoreHaptics GameController QuartzCore Metal)
        find_library(_fwk_${_fwk} ${_fwk} REQUIRED)
        if(TARGET SDL2::SDL2)
            set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                    INTERFACE_LINK_LIBRARIES "${_fwk_${_fwk}}")
        endif()
    endforeach()

    set(SDL2_FOUND TRUE)
    find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
    return()
endif()

# =============================================================================
# Android 18+
# =============================================================================
if(CMAKE_SYSTEM_NAME STREQUAL "Android")
    message(STATUS "SDL2Config: configuring for Android  ABI=${ANDROID_ABI}")

    set(_SDL2_ANDROID_ROOTS
            "${SDL2_ANDROID_DIR}"
            "${SDL2_ROOT}/lib/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/lib/android/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/third_party/SDL2/lib/android/${ANDROID_ABI}"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/lib/android/${ANDROID_ABI}"
    )

    find_path(SDL2_INCLUDE_DIR SDL.h
            PATH_SUFFIXES SDL2
            PATHS "${CMAKE_SOURCE_DIR}/third_party/SDL2/include"
            "${CMAKE_SOURCE_DIR}/vendor/SDL2/include"
            "${SDL2_ROOT}/include"
    )
    find_library(SDL2_LIB
            NAMES SDL2 SDL2-static libSDL2 libSDL2-static
            PATHS ${_SDL2_ANDROID_ROOTS}
    )

    if(SDL2_INCLUDE_DIR AND SDL2_LIB)
        set(SDL2_INCLUDE_DIRS "${SDL2_INCLUDE_DIR}")
        set(SDL2_LIBRARIES    "${SDL2_LIB}")
        _sdl2_create_target("${SDL2_LIB}" "${SDL2_INCLUDE_DIR}" STATIC)
        message(STATUS "SDL2Config (Android/${ANDROID_ABI}): ${SDL2_LIB}")
    else()
        message(STATUS "SDL2Config (Android): no pre-built lib — fetching source")
        include(FetchContent)
        FetchContent_Declare(SDL2_src
                GIT_REPOSITORY https://github.com/libsdl-org/SDL.git
                GIT_TAG        release-2.30.3
                GIT_SHALLOW    TRUE
        )
        set(SDL_SHARED OFF CACHE BOOL "" FORCE)
        set(SDL_STATIC ON  CACHE BOOL "" FORCE)
        set(SDL_TEST   OFF CACHE BOOL "" FORCE)
        FetchContent_MakeAvailable(SDL2_src)

        set(SDL2_INCLUDE_DIRS "${sdl2_src_SOURCE_DIR}/include")
        set(SDL2_LIBRARIES    SDL2-static)
        if(NOT TARGET SDL2::SDL2)
            add_library(SDL2::SDL2 ALIAS SDL2-static)
        endif()
    endif()

    # Required Android NDK libs
    foreach(_ndklib android log EGL GLESv2 OpenSLES)
        find_library(_ndklib_${_ndklib} ${_ndklib})
        if(_ndklib_${_ndklib} AND TARGET SDL2::SDL2)
            set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                    INTERFACE_LINK_LIBRARIES "${_ndklib_${_ndklib}}")
        endif()
    endforeach()

    set(SDL2_FOUND TRUE)
    find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
    return()
endif()

# =============================================================================
# macOS — delegate to Homebrew's own SDL2Config.cmake if present
# =============================================================================
if(APPLE)
    find_program(_BREW brew)
    if(_BREW)
        execute_process(
                COMMAND         "${_BREW}" --prefix sdl2
                OUTPUT_VARIABLE _SDL2_BREW_PFX
                OUTPUT_STRIP_TRAILING_WHITESPACE
                ERROR_QUIET RESULT_VARIABLE _RC
        )
        if(_RC EQUAL 0 AND _SDL2_BREW_PFX)
            set(_brew_cfg "${_SDL2_BREW_PFX}/lib/cmake/SDL2/SDL2Config.cmake")
            if(EXISTS "${_brew_cfg}" AND NOT "${_brew_cfg}" STREQUAL "${CMAKE_CURRENT_LIST_FILE}")
                message(STATUS "SDL2Config: delegating to Homebrew → ${_brew_cfg}")
                include("${_brew_cfg}")
                return()
            endif()
        endif()
    endif()
endif()

# =============================================================================
# Linux — try pkg-config
# =============================================================================
if(UNIX AND NOT APPLE)
    find_package(PkgConfig QUIET)
    if(PKG_CONFIG_FOUND)
        pkg_check_modules(_PKG_SDL2 QUIET sdl2)
        if(_PKG_SDL2_FOUND)
            set(SDL2_INCLUDE_DIRS "${_PKG_SDL2_INCLUDE_DIRS}")
            set(SDL2_LIBRARIES    "${_PKG_SDL2_LIBRARIES}")
            if(NOT TARGET SDL2::SDL2)
                add_library(SDL2::SDL2 INTERFACE IMPORTED)
                set_target_properties(SDL2::SDL2 PROPERTIES
                        INTERFACE_INCLUDE_DIRECTORIES "${_PKG_SDL2_INCLUDE_DIRS}"
                        INTERFACE_LINK_LIBRARIES      "${_PKG_SDL2_LIBRARIES}"
                        INTERFACE_COMPILE_OPTIONS     "${_PKG_SDL2_CFLAGS_OTHER}"
                )
            endif()
            set(SDL2_VERSION "${_PKG_SDL2_VERSION}")
            set(SDL2_FOUND TRUE)
            message(STATUS "SDL2Config (Linux pkg-config): ${SDL2_VERSION}")
            find_package_handle_standard_args(SDL2 DEFAULT_MSG SDL2_LIBRARIES SDL2_INCLUDE_DIRS)
            return()
        endif()
    endif()
endif()

# =============================================================================
# Desktop fallback — manual find_path / find_library
# =============================================================================
find_path(SDL2_INCLUDE_DIR SDL.h
        PATH_SUFFIXES SDL2
        PATHS
        "${SDL2_ROOT}/include"
        /opt/homebrew/include
        /opt/homebrew/opt/sdl2/include
        /usr/local/include
        /usr/include
        "C:/SDL2/include"
        "$ENV{PROGRAMFILES}/SDL2/include"
)

find_library(SDL2_LIB
        NAMES SDL2 SDL2-static libSDL2
        PATHS
        "${SDL2_ROOT}/lib"
        /opt/homebrew/lib
        /opt/homebrew/opt/sdl2/lib
        /usr/local/lib
        /usr/lib
        "C:/SDL2/lib/x64"
        "$ENV{PROGRAMFILES}/SDL2/lib/x64"
)

find_library(SDL2MAIN_LIB
        NAMES SDL2main
        PATHS
        "${SDL2_ROOT}/lib"
        /opt/homebrew/lib
        /opt/homebrew/opt/sdl2/lib
        /usr/local/lib
        "C:/SDL2/lib/x64"
)

find_package_handle_standard_args(SDL2
        REQUIRED_VARS SDL2_LIB SDL2_INCLUDE_DIR
        FAIL_MESSAGE
        "SDL2 not found.\n"
        "  macOS : brew install sdl2\n"
        "  Ubuntu: sudo apt install libsdl2-dev\n"
        "  Windows: vcpkg install sdl2  or set SDL2_ROOT=/path/to/SDL2"
)

if(SDL2_FOUND)
    set(SDL2_INCLUDE_DIRS "${SDL2_INCLUDE_DIR}")
    set(SDL2_LIBRARIES    "${SDL2_LIB}")

    _sdl2_create_target("${SDL2_LIB}" "${SDL2_INCLUDE_DIR}" UNKNOWN)

    if(SDL2MAIN_LIB AND NOT TARGET SDL2::SDL2main)
        add_library(SDL2::SDL2main UNKNOWN IMPORTED)
        set_target_properties(SDL2::SDL2main PROPERTIES
                IMPORTED_LOCATION "${SDL2MAIN_LIB}")
    endif()

    if(WIN32)
        set_property(TARGET SDL2::SDL2 APPEND PROPERTY
                INTERFACE_LINK_LIBRARIES winmm imm32 version setupapi)
    endif()
endif()

mark_as_advanced(SDL2_INCLUDE_DIR SDL2_LIB SDL2MAIN_LIB)