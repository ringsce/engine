# ============================================================================
#  FindFPC.cmake
#  Auto-detect FreePascal compiler, cross-compilers, and unit paths.
#
#  Exposes:
#      FPC_EXECUTABLE      (native/desktop compiler - whatever's on PATH)
#      FPC_VERSION
#      FPC_CFG_FILE
#      FPC_ROOT
#      FPC_UNIT_PATHS      (RTL/fcl/packages search paths for FPC_EXECUTABLE)
#      FPCUPDELUXE_ROOT     (~/fpcupdeluxe if present, else empty)
#      FPC_CROSS_EXECUTABLE (fpcupdeluxe's own fpc for this host - has the
#                             prebuilt cross-target RTLs; falls back to
#                             FPC_EXECUTABLE if fpcupdeluxe isn't installed)
#      FPC_TARGETS         (list of "<cpu>-<os>" pairs with a prebuilt RTL
#                            under FPCUPDELUXE_ROOT/fpc/units/ - this is what
#                            actually gates whether a cross target can build,
#                            not the presence of a ppcross* binary)
#
#  Provides helper functions:
#      fpc_add_executable(TARGET SOURCE)
#      fpc_add_cross_target(TARGET CPU_OS OUTPUT SOURCE)
#
#  These two functions are generic single-unit-path FPC invocations. They're
#  enough for a plain "one .lpr, no extra dependencies" cross-compile, but
#  every real cross-compile target in this repo (see build_windows_macos.sh,
#  build_ios_macos.sh) needs more than that - vendored SDL2/SDL2_image/
#  SDL2_ttf unit and library paths, sysroot flags, extra linked libraries,
#  and in iOS's case a separate Objective-C shim and a two-pass compile
#  workaround. The root CMakeLists.txt does NOT use these functions to
#  define ccg_sdl's platform targets for that reason - it wraps the
#  already-correct shell scripts instead. These functions are kept available
#  for genuinely simple future cross-compile needs, not as the mechanism
#  behind the real per-platform targets.
# ============================================================================

include_guard(GLOBAL)

set(FPC_FOUND FALSE)

# ----------------------------------------------------------------------------
# Helper: Normalize a path
# ----------------------------------------------------------------------------
function(_normalize OUT INPUT)
    if(EXISTS "${INPUT}")
        file(REAL_PATH "${INPUT}" RESOLVED)
        set(${OUT} "${RESOLVED}" PARENT_SCOPE)
    endif()
endfunction()

# ----------------------------------------------------------------------------
# Search candidates
# ----------------------------------------------------------------------------
set(_FPC_CANDIDATES
    "$ENV{FPC}"
    "$ENV{FPC_HOME}/bin/fpc"
    "$ENV{HOME}/fpcupdeluxe/compilers/*/bin/*/fpc"
    "/usr/bin/fpc"
    "/usr/local/bin/fpc"
    "C:/FPC/bin/*/fpc.exe"
    "C:/fpcupdeluxe/fpc/bin/*/fpc.exe"
    "C:/Program Files/FPC/*/bin/*/fpc.exe"
)

# ----------------------------------------------------------------------------
# Locate FPC
# ----------------------------------------------------------------------------
foreach(cand ${_FPC_CANDIDATES})
    file(GLOB _TMP "${cand}")
    foreach(p ${_TMP})
        if(EXISTS "${p}")
            _normalize(FPC_EXECUTABLE "${p}")
            break()
        endif()
    endforeach()
    if(FPC_EXECUTABLE)
        break()
    endif()
endforeach()

# Try PATH fallback
if(NOT FPC_EXECUTABLE)
    find_program(FPC_EXECUTABLE NAMES fpc fpc.exe)
endif()

if(NOT FPC_EXECUTABLE)
    message(STATUS "FindFPC: fpc not found!")
    return()
endif()

# ----------------------------------------------------------------------------
# Detect FPC Version
# ----------------------------------------------------------------------------
execute_process(
    COMMAND "${FPC_EXECUTABLE}" -iV
    OUTPUT_VARIABLE FPC_VERSION
    OUTPUT_STRIP_TRAILING_WHITESPACE
)

# ----------------------------------------------------------------------------
# Locate fpc.cfg
# ----------------------------------------------------------------------------
execute_process(
    COMMAND "${FPC_EXECUTABLE}" -va
    OUTPUT_VARIABLE _FPC_VERBOSE
    ERROR_QUIET
)

string(REGEX MATCHALL "Reading config file ([^ \n]+)" _CONFIG_MATCHES "${_FPC_VERBOSE}")

if(_CONFIG_MATCHES)
    list(GET _CONFIG_MATCHES 0 _CFGLINE)
    string(REGEX REPLACE "Reading config file " "" FPC_CFG_FILE "${_CFGLINE}")
endif()

# ----------------------------------------------------------------------------
# Deduce FPC Root
# ----------------------------------------------------------------------------
get_filename_component(FPC_BIN_DIR "${FPC_EXECUTABLE}" DIRECTORY)
get_filename_component(FPC_ROOT     "${FPC_BIN_DIR}" DIRECTORY)

_normalize(FPC_ROOT "${FPC_ROOT}")

# ----------------------------------------------------------------------------
# Detect unit paths
# ----------------------------------------------------------------------------
set(FPC_UNIT_PATHS "")

foreach(sub rtl fcl packages)
    if(EXISTS "${FPC_ROOT}/${sub}")
        list(APPEND FPC_UNIT_PATHS "${FPC_ROOT}/${sub}")
    endif()
endforeach()

# ----------------------------------------------------------------------------
# Detect the fpcupdeluxe toolchain and its prebuilt cross-target RTLs.
#
# A ppcross* binary sitting next to whatever `fpc` happens to be on PATH
# doesn't tell you anything real here - this project's cross targets (iOS,
# Android, Windows, Linux ARM) are all built via the fpcupdeluxe toolchain at
# ~/fpcupdeluxe (see CLAUDE.md), which lays out one prebuilt RTL per
# "<cpu>-<os>" pair under fpc/units/ (e.g. aarch64-ios, aarch64-win64,
# x86_64-linux). Whether that unit set exists is what actually gates whether
# a target can build, so that's what gets scanned instead.
# ----------------------------------------------------------------------------
if(NOT FPCUPDELUXE_ROOT)
    if(EXISTS "$ENV{FPCUPDELUXE_ROOT}")
        _normalize(FPCUPDELUXE_ROOT "$ENV{FPCUPDELUXE_ROOT}")
    elseif(EXISTS "$ENV{HOME}/fpcupdeluxe")
        _normalize(FPCUPDELUXE_ROOT "$ENV{HOME}/fpcupdeluxe")
    endif()
endif()

set(FPC_TARGETS "")
set(FPC_CROSS_EXECUTABLE "${FPC_EXECUTABLE}")

if(FPCUPDELUXE_ROOT AND EXISTS "${FPCUPDELUXE_ROOT}/fpc/units")
    file(GLOB _UNIT_DIRS LIST_DIRECTORIES true "${FPCUPDELUXE_ROOT}/fpc/units/*")
    foreach(_dir ${_UNIT_DIRS})
        if(IS_DIRECTORY "${_dir}")
            get_filename_component(_triple "${_dir}" NAME)
            # Expect "<cpu>-<os>" (e.g. aarch64-ios); skip anything else that
            # might land in units/ unexpectedly.
            if(_triple MATCHES "^[a-z0-9_]+-[a-z0-9_]+$")
                list(APPEND FPC_TARGETS "${_triple}")
            endif()
        endif()
    endforeach()

    # The fpcupdeluxe fpc for THIS host (e.g. aarch64-darwin on Apple
    # Silicon) is the one that actually knows about all those targets -
    # prefer it over FPC_EXECUTABLE (which may just be a plain desktop
    # build, e.g. Homebrew's fpc, with no cross-target units at all).
    if(CMAKE_HOST_SYSTEM_PROCESSOR MATCHES "^(arm64|aarch64)$")
        set(_host_cpu "aarch64")
    elseif(CMAKE_HOST_SYSTEM_PROCESSOR MATCHES "^(x86_64|amd64|AMD64)$")
        set(_host_cpu "x86_64")
    else()
        set(_host_cpu "${CMAKE_HOST_SYSTEM_PROCESSOR}")
    endif()
    string(TOLOWER "${CMAKE_HOST_SYSTEM_NAME}" _host_os)
    if(_host_os STREQUAL "darwin")
        set(_host_os "darwin")
    endif()
    set(_host_triple "${_host_cpu}-${_host_os}")

    if(EXISTS "${FPCUPDELUXE_ROOT}/fpc/bin/${_host_triple}/fpc")
        _normalize(FPC_CROSS_EXECUTABLE "${FPCUPDELUXE_ROOT}/fpc/bin/${_host_triple}/fpc")
    endif()
endif()

# ----------------------------------------------------------------------------
# Mark found
# ----------------------------------------------------------------------------
set(FPC_FOUND TRUE)

message(STATUS "\n======== FPC DETECTED ========")
message(STATUS "FPC Executable: ${FPC_EXECUTABLE}")
message(STATUS "FPC Version:    ${FPC_VERSION}")
message(STATUS "FPC Root:       ${FPC_ROOT}")
message(STATUS "FPC Config:     ${FPC_CFG_FILE}")
message(STATUS "Units:          ${FPC_UNIT_PATHS}")
if(FPCUPDELUXE_ROOT)
    message(STATUS "fpcupdeluxe:    ${FPCUPDELUXE_ROOT}")
    message(STATUS "Cross fpc:      ${FPC_CROSS_EXECUTABLE}")
endif()
message(STATUS "Cross targets:  ${FPC_TARGETS}")
message(STATUS "=================================\n")

# ============================================================================
#  FUNCTION: fpc_add_executable(target source)
# ============================================================================
function(fpc_add_executable TARGET SOURCE)
    add_custom_command(
        OUTPUT "${CMAKE_BINARY_DIR}/${TARGET}"
        COMMAND "${FPC_EXECUTABLE}" "-O2" "-S2" "-XX" "-Xs"
                "-Fu${FPC_UNIT_PATHS}"
                "-o${CMAKE_BINARY_DIR}/${TARGET}"
                "${SOURCE}"
        DEPENDS "${SOURCE}"
        WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
    )
    add_custom_target(${TARGET} ALL DEPENDS "${CMAKE_BINARY_DIR}/${TARGET}")
endfunction()

# ============================================================================
#  FUNCTION: fpc_add_cross_target(target cpu-os output source)
#
#  Generic single-unit-path cross-compile: `fpc -T<os> -P<cpu> -Fu<units>
#  -o<output> <source>`, via FPC_CROSS_EXECUTABLE (the fpcupdeluxe fpc for
#  this host, which is what actually has these targets' RTLs) if available.
#  See the file header - this is NOT what backs ccg_sdl's real per-platform
#  targets, which need SDL2 units, sysroot flags, etc. that this plain
#  invocation doesn't provide.
# ============================================================================
function(fpc_add_cross_target TARGET CPU_OS OUTPUT SOURCE)
    string(REPLACE "-" ";" PARTS "${CPU_OS}")
    list(GET PARTS 0 CPU)
    list(GET PARTS 1 OS)

    set(_units "${FPCUPDELUXE_ROOT}/fpc/units/${CPU_OS}")
    if(NOT EXISTS "${_units}")
        message(FATAL_ERROR "fpc_add_cross_target(${TARGET}): no prebuilt RTL at ${_units} - is '${CPU_OS}' in FPC_TARGETS?")
    endif()

    add_custom_command(
        OUTPUT "${OUTPUT}"
        COMMAND "${FPC_CROSS_EXECUTABLE}"
            "-T${OS}" "-P${CPU}"
            "-Fu${_units}"
            "-o${OUTPUT}"
            "${SOURCE}"
        DEPENDS "${SOURCE}"
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        COMMENT "Cross-compiling ${TARGET} for ${CPU_OS}"
    )

    add_custom_target(${TARGET} ALL DEPENDS "${OUTPUT}")
endfunction()
