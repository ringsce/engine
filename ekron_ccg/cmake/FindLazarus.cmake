# ============================================================================
#  FindLazarus.cmake
#
#  This module locates:
#      - lazbuild
#      - Lazarus installation directory
#      - LCL unit paths (optional)
#
#  Variables provided:
#      LAZBUILD_EXECUTABLE     = full path to lazbuild
#      LAZARUS_DIR             = Lazarus root dir
#      LAZARUS_LCL_PATH        = LCL path (optional)
#      LAZARUS_FOUND           = TRUE/FALSE
#
#  Example:
#       find_package(Lazarus REQUIRED)
#       message("Lazbuild: ${LAZBUILD_EXECUTABLE}")
# ============================================================================

include_guard(GLOBAL)

set(LAZARUS_FOUND FALSE)

# ----------------------------------------------------------------------------
# Helper: Normalize paths
# ----------------------------------------------------------------------------
function(_normalize _out _path)
    if(EXISTS "${_path}")
        file(REAL_PATH "${_path}" __fixed)
        set(${_out} "${__fixed}" PARENT_SCOPE)
    endif()
endfunction()

# ----------------------------------------------------------------------------
# Default search locations for lazbuild
# ----------------------------------------------------------------------------
set(_LAZBUILD_CANDIDATES
    "$ENV{LAZBUILD}"
    "$ENV{LAZARUS_HOME}/lazbuild"
    "$ENV{LAZARUS_HOME}/lazbuild.exe"
    "$ENV{HOME}/lazarus/lazbuild"
    "$ENV{HOME}/fpcupdeluxe/lazarus/lazbuild"
    "$ENV{HOME}/fpcupdeluxe/lazarus/lazbuild.exe"
    "/usr/bin/lazbuild"
    "/usr/local/bin/lazbuild"
    "/Applications/Lazarus/lazbuild"
    "/Applications/Lazarus/lazbuild.app/Contents/MacOS/lazbuild"
    "C:/lazarus/lazbuild.exe"
    "C:/FPC/lazarus/lazbuild.exe"
    "C:/fpcupdeluxe/lazarus/lazbuild.exe"
    "C:/msys64/mingw64/bin/lazbuild.exe"
)

# ----------------------------------------------------------------------------
# Try to find lazbuild manually
# ----------------------------------------------------------------------------
foreach(_CAND ${_LAZBUILD_CANDIDATES})
    if(EXISTS "${_CAND}")
        _normalize(LAZBUILD_EXECUTABLE "${_CAND}")
        break()
    endif()
endforeach()

# ----------------------------------------------------------------------------
# Also try using search PATH
# ----------------------------------------------------------------------------
if(NOT LAZBUILD_EXECUTABLE)
    find_program(LAZBUILD_EXECUTABLE
        NAMES lazbuild lazbuild.exe
    )
endif()

# ----------------------------------------------------------------------------
# If still not found → fail
# ----------------------------------------------------------------------------
if(NOT LAZBUILD_EXECUTABLE)
    message(STATUS "FindLazarus: lazbuild not found")
    set(LAZARUS_FOUND FALSE)
    return()
endif()

# ----------------------------------------------------------------------------
# Determine LAZARUS_DIR from lazbuild location
# ----------------------------------------------------------------------------
get_filename_component(LAZARUS_DIR "${LAZBUILD_EXECUTABLE}" DIRECTORY)
get_filename_component(LAZARUS_DIR "${LAZARUS_DIR}" DIRECTORY)

# Example:
#   /Applications/Lazarus/lazbuild → /Applications/Lazarus
#   ~/fpcupdeluxe/lazarus/lazbuild → ~/fpcupdeluxe/lazarus

# Normalize path
_normalize(LAZARUS_DIR "${LAZARUS_DIR}")

# ----------------------------------------------------------------------------
# Try to detect LCL units (optional)
# ----------------------------------------------------------------------------
set(_LCL_CANDIDATES
    "${LAZARUS_DIR}/lcl/units"
    "${LAZARUS_DIR}/lcl/units/*"
    "${LAZARUS_DIR}/components/lcl/units"
    "${LAZARUS_DIR}/lcl"
)

foreach(_CAND ${_LCL_CANDIDATES})
    file(GLOB _LCLP "${_CAND}")
    foreach(path ${_LCLP})
        if(IS_DIRECTORY "${path}")
            set(LAZARUS_LCL_PATH "${path}")
            break()
        endif()
    endforeach()
endforeach()

# ----------------------------------------------------------------------------
# Mark as found
# ----------------------------------------------------------------------------
set(LAZARUS_FOUND TRUE)

message(STATUS "\n===== Lazarus detected =====")
message(STATUS " lazbuild:     ${LAZBUILD_EXECUTABLE}")
message(STATUS " lazarus dir:  ${LAZARUS_DIR}")
message(STATUS " lcl path:     ${LAZARUS_LCL_PATH}")
message(STATUS "=================================\n")
