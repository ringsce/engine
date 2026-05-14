# =============================================================================
# cmake/DownloadSDL2iOS.cmake
#
# Builds a static SDL2 library for iOS arm64 at CMake configure time.
# SDL2 2.x DMG = macOS only. No pre-built iOS XCFramework exists for SDL2.
#
# Sets in caller scope:
#   SDL2_IOS_LIB  — absolute path to libSDL2.a
#   SDL2_IOS_INC  — absolute path to SDL2 headers directory
# =============================================================================

set(_SDL2_VERSION "2.30.3")
set(_SDL2_TAR_URL
        "https://github.com/libsdl-org/SDL/releases/download/release-${_SDL2_VERSION}/SDL2-${_SDL2_VERSION}.tar.gz")

# All output goes under lib/ios/ in the source tree so it survives cmake reruns
set(_IOS_DIR      "${CMAKE_SOURCE_DIR}/lib/ios")
set(_SDL2_SRC_DIR "${_IOS_DIR}/SDL2-src")
set(_SDL2_BLD_DIR "${_IOS_DIR}/SDL2-build")
set(_SDL2_FINAL   "${_IOS_DIR}/libSDL2.a")

# Export to caller
set(SDL2_IOS_LIB "${_SDL2_FINAL}")
set(SDL2_IOS_INC "${_SDL2_SRC_DIR}/include")

# Already done — skip everything
if(EXISTS "${_SDL2_FINAL}" AND EXISTS "${_SDL2_SRC_DIR}/include/SDL.h")
    message(STATUS "SDL2 (iOS static) already built: ${_SDL2_FINAL}")
    return()
endif()

message(STATUS "SDL2 (iOS): building static lib from source (${_SDL2_VERSION})...")

find_program(CURL_EXE curl REQUIRED)
find_program(TAR_EXE  tar  REQUIRED)

# ── Download ──────────────────────────────────────────────────────────────────
set(_TAR_PATH "${CMAKE_BINARY_DIR}/SDL2-${_SDL2_VERSION}.tar.gz")
if(NOT EXISTS "${_TAR_PATH}")
    message(STATUS "  Downloading ${_SDL2_TAR_URL}")
    execute_process(
            COMMAND "${CURL_EXE}" -L --progress-bar
            "${_SDL2_TAR_URL}" -o "${_TAR_PATH}"
            RESULT_VARIABLE _rc
    )
    if(NOT _rc EQUAL 0)
        message(FATAL_ERROR "curl failed (exit ${_rc}).\nURL: ${_SDL2_TAR_URL}")
    endif()
endif()

# ── Extract into a clean temp dir, then rename ────────────────────────────────
# tar -xzf without --strip-components creates SDL2-2.30.3/ inside the target.
# We extract into a throw-away dir, then rename the versioned folder.
if(NOT EXISTS "${_SDL2_SRC_DIR}/CMakeLists.txt")
    set(_EXTRACT_TMP "${CMAKE_BINARY_DIR}/SDL2_extract_tmp")
    file(REMOVE_RECURSE "${_EXTRACT_TMP}")
    file(MAKE_DIRECTORY "${_EXTRACT_TMP}")

    message(STATUS "  Extracting SDL2 source...")
    execute_process(
            COMMAND "${TAR_EXE}" -xzf "${_TAR_PATH}" -C "${_EXTRACT_TMP}"
            RESULT_VARIABLE _rc
    )
    if(NOT _rc EQUAL 0)
        message(FATAL_ERROR "tar extraction failed (exit ${_rc})")
    endif()

    # The tarball unpacks as SDL2-2.30.3/ — find it
    file(GLOB _extracted LIST_DIRECTORIES TRUE "${_EXTRACT_TMP}/SDL2-*")
    if(NOT _extracted)
        file(GLOB _extracted LIST_DIRECTORIES TRUE "${_EXTRACT_TMP}/*")
    endif()
    list(GET _extracted 0 _extracted_dir)

    if(NOT EXISTS "${_extracted_dir}/CMakeLists.txt")
        message(FATAL_ERROR
                "SDL2 source not found after extraction.\n"
                "Looked in: ${_EXTRACT_TMP}\n"
                "Found: ${_extracted_dir}")
    endif()

    file(MAKE_DIRECTORY "${_IOS_DIR}")
    file(REMOVE_RECURSE "${_SDL2_SRC_DIR}")
    file(RENAME "${_extracted_dir}" "${_SDL2_SRC_DIR}")
    file(REMOVE_RECURSE "${_EXTRACT_TMP}")
endif()

if(NOT EXISTS "${_SDL2_SRC_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "SDL2 source missing at ${_SDL2_SRC_DIR}")
endif()

# ── Configure SDL2 for iOS arm64 ──────────────────────────────────────────────
file(MAKE_DIRECTORY "${_SDL2_BLD_DIR}")
message(STATUS "  Configuring SDL2 for iOS arm64...")

execute_process(
        COMMAND "${CMAKE_COMMAND}" "${_SDL2_SRC_DIR}"
        -G Xcode
        -DCMAKE_SYSTEM_NAME=iOS
        -DCMAKE_OSX_ARCHITECTURES=arm64
        -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0
        -DCMAKE_OSX_SYSROOT=iphoneos
        -DSDL_SHARED=OFF
        -DSDL_STATIC=ON
        -DSDL_TEST=OFF
        -DSDL_VULKAN=OFF
        -DSDL_METAL=ON
        -DSDL_RENDER_METAL=ON
        -DSDL_OPENGLES=ON
        -DSDL_AUDIO=ON
        -DSDL_HAPTIC=ON
        -DCMAKE_ARCHIVE_OUTPUT_DIRECTORY="${_SDL2_BLD_DIR}"
        -DCMAKE_XCODE_ATTRIBUTE_ONLY_ACTIVE_ARCH=NO
        -DCMAKE_XCODE_ATTRIBUTE_ENABLE_BITCODE=NO
        WORKING_DIRECTORY "${_SDL2_BLD_DIR}"
        RESULT_VARIABLE _rc
        ERROR_VARIABLE  _err
)
if(NOT _rc EQUAL 0)
    message(FATAL_ERROR "SDL2 configure failed (exit ${_rc}):\n${_err}")
endif()

# ── Build ─────────────────────────────────────────────────────────────────────
message(STATUS "  Building SDL2 for iOS arm64 (~60 s)...")

execute_process(
        COMMAND "${CMAKE_COMMAND}" --build "${_SDL2_BLD_DIR}"
        --config Release
        --target SDL2-static
        -- -sdk iphoneos -arch arm64
        WORKING_DIRECTORY "${_SDL2_BLD_DIR}"
        RESULT_VARIABLE _rc
        ERROR_VARIABLE  _err
)

# Xcode may put the .a in a configuration sub-folder — search for it
file(GLOB_RECURSE _libs "${_SDL2_BLD_DIR}/*.a")
set(_found_lib "")
foreach(_l ${_libs})
    get_filename_component(_n "${_l}" NAME)
    if(_n MATCHES "^libSDL2[^m]" OR _n STREQUAL "libSDL2.a")
        set(_found_lib "${_l}")
        break()
    endif()
endforeach()

if(NOT _found_lib)
    message(FATAL_ERROR
            "SDL2 build failed — libSDL2.a not found under ${_SDL2_BLD_DIR}.\n"
            "Error output:\n${_err}\n"
            "Try supplying a pre-built lib:\n"
            "  -DSDL2_IOS_DIR=/path/to/dir/containing/libSDL2.a")
endif()

# Copy to canonical location and clean up
configure_file("${_found_lib}" "${_SDL2_FINAL}" COPYONLY)
file(REMOVE "${_TAR_PATH}")

set(SDL2_IOS_LIB "${_SDL2_FINAL}")
set(SDL2_IOS_INC "${_SDL2_SRC_DIR}/include")
message(STATUS "SDL2 (iOS static) ready: ${_SDL2_FINAL}")