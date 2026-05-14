# ============================================================================
#  FindFPC.cmake
#  Auto-detect FreePascal compiler, cross-compilers, and unit paths.
#
#  Exposes:
#      FPC_EXECUTABLE
#      FPC_VERSION
#      FPC_CFG_FILE
#      FPC_ROOT
#      FPC_UNIT_PATHS
#      FPC_TARGETS         (list of available cross-compiler targets)
#
#  Provides helper functions:
#      fpc_add_executable(TARGET SOURCE)
#      fpc_add_cross_target(TARGET CPU_OS OUTPUT)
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
# Detect cross-compilers
# ----------------------------------------------------------------------------
file(GLOB _CROSS "${FPC_BIN_DIR}/ppcross*")

set(FPC_TARGETS "")

foreach(cc ${_CROSS})
    get_filename_component(name "${cc}" NAME_WE)

    # ppcrossx64   → x86_64-linux
    # ppcrossa64   → aarch64-linux
    # ppcrossarm   → arm-linux
    # ppcross386   → i386-linux

    if(name MATCHES "ppcross(.+)")
        set(cpu "${CMAKE_MATCH_1}")

        # crude mapping based on FPC conventions
        if(cpu STREQUAL "x64")
            set(triple "x86_64-linux")
        elseif(cpu STREQUAL "386")
            set(triple "i386-linux")
        elseif(cpu STREQUAL "a64")
            set(triple "aarch64-linux")
        elseif(cpu STREQUAL "arm")
            set(triple "arm-linux")
        else()
            set(triple "${cpu}-unknown")
        endif()

        list(APPEND FPC_TARGETS "${triple}")
    endif()
endforeach()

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
#  FUNCTION: fpc_add_cross_target(target cpu-os output)
# ============================================================================
function(fpc_add_cross_target TARGET CPU_OS OUTPUT)
    # Example CPU_OS: aarch64-darwin, x86_64-linux, arm-android
    string(REPLACE "-" ";" PARTS "${CPU_OS}")
    list(GET PARTS 0 CPU)
    list(GET PARTS 1 OS)

    set(CCROSS "${FPC_BIN_DIR}/ppcross${CPU}")

    if(NOT EXISTS "${CCROSS}")
        message(FATAL_ERROR "Cross-compiler ${CCROSS} not found!")
    endif()

    add_custom_command(
        OUTPUT "${OUTPUT}"
        COMMAND "${CCROSS}"
            "-T${OS}" "-P${CPU}"
            "-Fu${FPC_UNIT_PATHS}"
            "-o${OUTPUT}"
            "${CMAKE_SOURCE_DIR}/Projects/ccg_sdl.lpr"
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
    )

    add_custom_target(${TARGET} ALL DEPENDS "${OUTPUT}")
endfunction()
