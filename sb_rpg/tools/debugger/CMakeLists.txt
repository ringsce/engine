# ============================================================================
# Valkyrie Tools — Kayte Script Debugger
# tools/debugger/CMakeLists.txt
#
# Platforms:  macOS 11+ · Windows 7+ · Linux AMD64 · Linux ARM64
# Requires:   Qt6 Core Gui Widgets Qml  ·  C++17
#
# Guix note:  Guix ships Qt6 config files built against a different CMake ABI.
# On Debian / Fedora with Guix as a secondary package manager, cmake_path
# CONVERT fails inside Qt6Config.cmake when the system CMake is used.
# This file detects that condition and steers find_package to the system Qt6
# (installed via apt / dnf) instead of the Guix-profile Qt6.
# ============================================================================

cmake_minimum_required(VERSION 3.21 FATAL_ERROR)
project(ValkyrieDebugger LANGUAGES CXX)

# ── C++ 17 standard ──────────────────────────────────────────────────────────
set(CMAKE_CXX_STANDARD          17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS        OFF)   # -std=c++17, not -std=gnu++17

# ============================================================================
#  Platform detection
#  Derives IS_* flags from CMake built-ins so the result is always correct
#  whether this file runs standalone or via add_subdirectory().
#  Parent-scope variables (IS_LINUX_AMD64 etc.) are accepted as-is when
#  already set; otherwise they are re-derived here.
# ============================================================================

# ── Reset / initialise ────────────────────────────────────────────────────────
set(_DBG_PLATFORM        "unknown")
set(_DBG_ARCH            "unknown")
set(_DBG_PLATFORM_OK     FALSE)   # becomes TRUE when a supported target is confirmed

# Inherit from parent scope when available (sb_rpg sets these).
# CMake requires each command on its own line — no inline if/set/endif.
if(NOT DEFINED IS_MACOS)
    set(IS_MACOS       FALSE)
endif()
if(NOT DEFINED IS_IOS)
    set(IS_IOS         FALSE)
endif()
if(NOT DEFINED IS_WINDOWS)
    set(IS_WINDOWS     FALSE)
endif()
if(NOT DEFINED IS_LINUX_AMD64)
    set(IS_LINUX_AMD64 FALSE)
endif()
if(NOT DEFINED IS_LINUX_ARM64)
    set(IS_LINUX_ARM64 FALSE)
endif()
if(NOT DEFINED IS_ANBERNIC)
    set(IS_ANBERNIC    FALSE)
endif()

# ── macOS 11+ ─────────────────────────────────────────────────────────────────
if(APPLE AND NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(IS_MACOS TRUE)
    set(_DBG_PLATFORM "macOS")

    # Enforce minimum deployment target
    if(NOT CMAKE_OSX_DEPLOYMENT_TARGET OR
       CMAKE_OSX_DEPLOYMENT_TARGET VERSION_LESS "11.0")
        set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING
            "Minimum macOS deployment target" FORCE)
    endif()

    if(CMAKE_OSX_DEPLOYMENT_TARGET VERSION_LESS "11.0")
        message(FATAL_ERROR
            "[Debugger] macOS 11.0+ required.\n"
            "  Set: cmake -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 ..")
    endif()

    # Detect architecture
    if(CMAKE_OSX_ARCHITECTURES MATCHES "arm64;x86_64|x86_64;arm64")
        set(_DBG_ARCH "universal (arm64 + x86_64)")
    elseif(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64" OR
           CMAKE_SYSTEM_PROCESSOR STREQUAL "arm64")
        set(_DBG_ARCH "arm64")
    else()
        set(_DBG_ARCH "x86_64")
    endif()

    set(_DBG_PLATFORM_OK TRUE)
    message(STATUS "[Debugger] Platform : macOS ${CMAKE_OSX_DEPLOYMENT_TARGET}+  ${_DBG_ARCH}")

# ── Windows 7+ ────────────────────────────────────────────────────────────────
elseif(WIN32)
    set(IS_WINDOWS TRUE)

    # Parse CMAKE_SYSTEM_VERSION (e.g. "6.1.7601" for Win7, "10.0.19041" for Win10)
    string(REPLACE "." ";" _DBG_WIN_PARTS "${CMAKE_SYSTEM_VERSION}")
    list(GET _DBG_WIN_PARTS 0 _DBG_WIN_MAJOR)
    list(GET _DBG_WIN_PARTS 1 _DBG_WIN_MINOR)

    # Reject anything older than Windows 7 (6.1)
    if(_DBG_WIN_MAJOR LESS 6 OR
       (_DBG_WIN_MAJOR EQUAL 6 AND _DBG_WIN_MINOR LESS 1))
        message(FATAL_ERROR
            "[Debugger] Windows 7 (6.1) or later is required.\n"
            "  Detected: ${CMAKE_SYSTEM_VERSION}")
    endif()

    # Map to a human-readable name + WinAPI surface level
    if(_DBG_WIN_MAJOR EQUAL 10)
        set(_DBG_PLATFORM "Windows 10/11")
        add_compile_definitions(_WIN32_WINNT=0x0A00)
    elseif(_DBG_WIN_MAJOR EQUAL 6 AND _DBG_WIN_MINOR EQUAL 3)
        set(_DBG_PLATFORM "Windows 8.1")
        add_compile_definitions(_WIN32_WINNT=0x0603)
    elseif(_DBG_WIN_MAJOR EQUAL 6 AND _DBG_WIN_MINOR EQUAL 2)
        set(_DBG_PLATFORM "Windows 8")
        add_compile_definitions(_WIN32_WINNT=0x0602)
    else()
        set(_DBG_PLATFORM "Windows 7")
        add_compile_definitions(_WIN32_WINNT=0x0601)
    endif()
    add_compile_definitions(WIN32_LEAN_AND_MEAN NOMINMAX)

    # Architecture
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "ARM64|aarch64")
        set(_DBG_ARCH "arm64")
    else()
        set(_DBG_ARCH "x86_64")
    endif()

    set(_DBG_PLATFORM_OK TRUE)
    message(STATUS "[Debugger] Platform : ${_DBG_PLATFORM}  ${_DBG_ARCH}  (${CMAKE_SYSTEM_VERSION})")

# ── Linux AMD64 ───────────────────────────────────────────────────────────────
elseif(UNIX AND NOT APPLE AND
       (CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64)$" OR IS_LINUX_AMD64))
    set(IS_LINUX_AMD64 TRUE)
    set(_DBG_PLATFORM  "Linux")
    set(_DBG_ARCH      "x86_64 (AMD64)")
    add_compile_definitions(LINUX_AMD64_BUILD)
    set(_DBG_PLATFORM_OK TRUE)
    message(STATUS "[Debugger] Platform : Linux  x86_64 (AMD64)")

# ── Linux aarch64 ─────────────────────────────────────────────────────────────
elseif(UNIX AND NOT APPLE AND
       (CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|ARM64)$" OR IS_LINUX_ARM64))
    set(IS_LINUX_ARM64 TRUE)
    set(_DBG_PLATFORM  "Linux")
    set(_DBG_ARCH      "aarch64 (ARM64)")
    add_compile_definitions(LINUX_ARM64_BUILD)
    set(_DBG_PLATFORM_OK TRUE)
    message(STATUS "[Debugger] Platform : Linux  aarch64 (ARM64)")

# ── Anbernic handheld ─────────────────────────────────────────────────────────
elseif(UNIX AND NOT APPLE AND IS_ANBERNIC)
    set(_DBG_PLATFORM  "Anbernic")
    set(_DBG_ARCH      "arm64")
    add_compile_definitions(LINUX_ARM64_BUILD ANBERNIC_BUILD)
    set(_DBG_PLATFORM_OK TRUE)
    message(STATUS "[Debugger] Platform : Anbernic  (Linux ARM64 / Rockchip)")

# ── Unsupported ───────────────────────────────────────────────────────────────
else()
    message(WARNING
        "[Debugger] Unrecognised platform (${CMAKE_SYSTEM_NAME} / "
        "${CMAKE_SYSTEM_PROCESSOR}) — attempting generic Unix build.")
    set(_DBG_PLATFORM_OK TRUE)   # let it try; linker will catch real problems
endif()

# ── Qt MOC / RCC / UIC — per-target only (do NOT set globally) ───────────────
# Setting these globally leaks into sibling subprojects and causes
# "AUTOGEN: No valid Qt version found for target …" warnings.
# They are set per-target below via set_target_properties().

# ============================================================================
#  Qt6 DETECTION
#  Strategy (in order):
#    1. Use Qt6_DIR from the CMake cache (user-supplied or previous run)
#    2. Detect system Qt6 (apt / dnf) and prefer it over Guix Qt6
#    3. Fall back to whatever find_package locates by default
# ============================================================================

# ── Step 1: steer away from Guix Qt6 on Linux ────────────────────────────────
# Guix installs into ~/.guix-profile/lib/cmake/Qt6.  That version's
# Qt6Config.cmake calls cmake_path(CONVERT …) with the wrong arity for the
# system CMake, producing a hard error.  We pre-set Qt6_DIR to the system
# location so CMake never opens the Guix config file.
if(UNIX AND NOT APPLE AND NOT DEFINED Qt6_DIR)
    # Try the most common system Qt6 cmake dirs (apt installs these)
    set(_QT6_SYSTEM_CANDIDATES
        "/usr/lib/x86_64-linux-gnu/cmake/Qt6"
        "/usr/lib/aarch64-linux-gnu/cmake/Qt6"
        "/usr/lib/arm-linux-gnueabihf/cmake/Qt6"
        "/usr/lib64/cmake/Qt6"          # Fedora / RHEL
        "/usr/share/cmake/Qt6"
    )
    foreach(_qt6_candidate IN LISTS _QT6_SYSTEM_CANDIDATES)
        if(EXISTS "${_qt6_candidate}/Qt6Config.cmake")
            set(Qt6_DIR "${_qt6_candidate}"
                CACHE PATH "Qt6 CMake config directory (system Qt6 preferred over Guix)")
            message(STATUS "[Debugger] Qt6_DIR → ${Qt6_DIR}  (system Qt6, bypasses Guix)")
            break()
        endif()
    endforeach()
endif()

# ── Step 2: find Qt6 (QUIET so a missing package is non-fatal) ───────────────
# We use QUIET here because:
#   a) The parent (sb_rpg) already guards this subdirectory behind QT6_ENABLED.
#   b) If the Guix Qt6 is still picked up, QUIET keeps the cmake_path error
#      from aborting the entire configure — we print a clear actionable message
#      and skip building the debugger instead.
find_package(Qt6 QUIET COMPONENTS Core Gui Widgets Qml)

if(NOT Qt6_FOUND)
    message(WARNING
        "[Debugger] Qt6 not found — ValkyrieDebugger will not be built.\n"
        "  On Debian/Ubuntu:  sudo apt install qt6-base-dev qt6-declarative-dev\n"
        "  On Fedora:         sudo dnf install qt6-qtbase-devel qt6-qtdeclarative-devel\n"
        "  On Guix (system):  guix install qtbase -- do NOT mix Guix Qt6 with system CMake\n"
        "  Or point directly: cmake -DQt6_DIR=/usr/lib/x86_64-linux-gnu/cmake/Qt6 ..")
    return()   # skip the rest of this file — no target defined, no link errors
endif()

message(STATUS "[Debugger] Qt6 ${Qt6_VERSION} found — ${Qt6_DIR}")

# ── Step 3: check C++17 support in this Qt6 build ────────────────────────────
if(Qt6_VERSION VERSION_LESS "6.0")
    message(FATAL_ERROR
        "[Debugger] Qt6.0+ required (found ${Qt6_VERSION}).\n"
        "Update your Qt6 installation.")
endif()

# ============================================================================
#  SOURCES
# ============================================================================
set(DEBUGGER_SOURCES
    main.cpp
    KayteSyntaxHighlighter.h
    KayteSyntaxHighlighter.cpp
    KayteEditor.h
    KayteEditor.cpp
    KayteDebugger.h
    KayteDebugger.cpp
)

# ============================================================================
#  macOS — generate .icns into the BUILD tree
#
#  Why build tree, not source tree?
#  CMake's MACOSX_PACKAGE_LOCATION only copies files it knows about at
#  add_executable() time.  Files generated into CMAKE_CURRENT_BINARY_DIR
#  are tracked correctly; source-tree files generated after configure are not.
# ============================================================================
set(DEBUGGER_ICNS "")   # default: no icon

if(APPLE)
    find_package(Python3 QUIET COMPONENTS Interpreter)

    set(_ICNS_SCRIPT  "${CMAKE_CURRENT_SOURCE_DIR}/res/make_icns.py")
    set(_ICNS_OUT_DIR "${CMAKE_CURRENT_BINARY_DIR}/res")
    set(_ICNS_FILE    "${_ICNS_OUT_DIR}/ValkyrieDebugger.icns")

    if(Python3_FOUND AND EXISTS "${_ICNS_SCRIPT}")
        file(MAKE_DIRECTORY "${_ICNS_OUT_DIR}")

        # Generate at configure time on first run
        if(NOT EXISTS "${_ICNS_FILE}")
            message(STATUS "[Debugger] Generating ValkyrieDebugger.icns …")
            execute_process(
                COMMAND "${Python3_EXECUTABLE}" "${_ICNS_SCRIPT}" "${_ICNS_OUT_DIR}"
                RESULT_VARIABLE _icns_rc
                ERROR_VARIABLE  _icns_err)
            if(NOT _icns_rc EQUAL 0)
                message(WARNING "[Debugger] make_icns.py failed — default icon used.\n${_icns_err}")
            else()
                message(STATUS "[Debugger] ✓ ValkyrieDebugger.icns → ${_ICNS_FILE}")
            endif()
        else()
            message(STATUS "[Debugger] ✓ ValkyrieDebugger.icns already up-to-date")
        endif()

        # Rebuild hook — reruns if the script changes
        add_custom_command(
            OUTPUT  "${_ICNS_FILE}"
            COMMAND "${Python3_EXECUTABLE}" "${_ICNS_SCRIPT}" "${_ICNS_OUT_DIR}"
            DEPENDS "${_ICNS_SCRIPT}"
            COMMENT "Regenerating ValkyrieDebugger.icns"
            VERBATIM)
        add_custom_target(GenerateDebuggerIcon ALL DEPENDS "${_ICNS_FILE}")

        set_source_files_properties("${_ICNS_FILE}" PROPERTIES
            GENERATED               TRUE
            MACOSX_PACKAGE_LOCATION Resources)

        set(DEBUGGER_ICNS "${_ICNS_FILE}")
        message(STATUS "[Debugger] ✓ Icon bundled from: ${DEBUGGER_ICNS}")

    else()
        message(WARNING
            "[Debugger] Python3 or res/make_icns.py not found.\n"
            "Place ValkyrieDebugger.icns in tools/debugger/res/ and re-run cmake.")
    endif()
endif()

# ============================================================================
#  EXECUTABLE TARGET
# ============================================================================
if(WIN32)
    # ── Windows ──────────────────────────────────────────────────────────────
    add_executable(ValkyrieDebugger WIN32 ${DEBUGGER_SOURCES})

elseif(APPLE)
    # ── macOS — .app bundle ──────────────────────────────────────────────────
    add_executable(ValkyrieDebugger MACOSX_BUNDLE
        ${DEBUGGER_SOURCES}
        ${DEBUGGER_ICNS})       # empty string is ignored by CMake — safe

    if(TARGET GenerateDebuggerIcon)
        add_dependencies(ValkyrieDebugger GenerateDebuggerIcon)
    endif()

    set_target_properties(ValkyrieDebugger PROPERTIES
        MACOSX_BUNDLE_BUNDLE_NAME          "Valkyrie Debugger"
        MACOSX_BUNDLE_BUNDLE_VERSION       "1.0.0"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "1.0.0"
        MACOSX_BUNDLE_ICON_FILE            "ValkyrieDebugger.icns"
        INSTALL_RPATH
            "@executable_path/../Frameworks;@loader_path/../Frameworks"
        BUILD_WITH_INSTALL_RPATH           TRUE)

    # Belt-and-suspenders: copy icon at POST_BUILD as well
    if(DEBUGGER_ICNS)
        add_custom_command(TARGET ValkyrieDebugger POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E make_directory
                "$<TARGET_BUNDLE_CONTENT_DIR:ValkyrieDebugger>/Resources"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${DEBUGGER_ICNS}"
                "$<TARGET_BUNDLE_CONTENT_DIR:ValkyrieDebugger>/Resources/ValkyrieDebugger.icns"
            COMMENT "Copying ValkyrieDebugger.icns into bundle Resources/")
    endif()

    # Ad-hoc codesign (allows local testing without a Developer certificate)
    add_custom_command(TARGET ValkyrieDebugger POST_BUILD
        COMMAND codesign --force --sign -
            "$<TARGET_BUNDLE_DIR:ValkyrieDebugger>" 2>/dev/null || true
        COMMENT "Ad-hoc signing ValkyrieDebugger.app")

elseif(IS_LINUX_AMD64 AND UNIX AND NOT APPLE)
    # ── Linux AMD64 ──────────────────────────────────────────────────────────
    add_executable(ValkyrieDebugger ${DEBUGGER_SOURCES})

elseif(IS_LINUX_ARM64 AND UNIX AND NOT APPLE)
    # ── Linux ARM64 ──────────────────────────────────────────────────────────
    add_executable(ValkyrieDebugger ${DEBUGGER_SOURCES})

elseif(IS_ANBERNIC AND UNIX AND NOT APPLE)
    # ── Anbernic handheld ────────────────────────────────────────────────────
    add_executable(ValkyrieDebugger ${DEBUGGER_SOURCES})

else()
    # ── Fallback for any other Unix (Hurd, BSDs, …) ──────────────────────────
    add_executable(ValkyrieDebugger ${DEBUGGER_SOURCES})
endif()

# ============================================================================
#  TARGET PROPERTIES — C++17, MOC, includes, definitions
# ============================================================================

# Enable Qt automation per-target (never globally)
set_target_properties(ValkyrieDebugger PROPERTIES
    AUTOMOC ON
    AUTORCC ON
    AUTOUIC ON)

target_include_directories(ValkyrieDebugger PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}")

# Compile definitions — only the tool marker; no QT_NO_KEYWORDS
target_compile_definitions(ValkyrieDebugger PRIVATE
    VALKYRIE_TOOL_DEBUGGER)

# Enforce C++17 on the target (belt-and-suspenders vs the project default)
target_compile_features(ValkyrieDebugger PRIVATE cxx_std_17)

# ============================================================================
#  LINK Qt6
# ============================================================================
target_link_libraries(ValkyrieDebugger PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::Qml)       # provides QJSEngine · QJSValue · QJSValueIterator

# ── Exclude Guix from the linker on Linux ─────────────────────────────────────
# CMAKE_IGNORE_PATH only affects find_*() — not the linker. Without this,
# the linker can still pull libQt6DBus.so from ~/.guix-profile/lib and produce
# "undefined reference to QString::arg_impl … @Qt_6" errors.
if(UNIX AND NOT APPLE)
    if(Qt6_DIR)
        get_filename_component(_DBG_QT6_LIB "${Qt6_DIR}/../.." ABSOLUTE)
    elseif(IS_LINUX_ARM64)
        set(_DBG_QT6_LIB "/usr/lib/aarch64-linux-gnu")
    else()
        set(_DBG_QT6_LIB "/usr/lib/x86_64-linux-gnu")
    endif()

    target_link_options(ValkyrieDebugger PRIVATE
        "-L${_DBG_QT6_LIB}"
        "-Wl,-rpath-link,${_DBG_QT6_LIB}"
        "-Wl,-rpath,${_DBG_QT6_LIB}:/usr/lib:/lib")

    message(STATUS "[Debugger] Linker Qt6 lib : ${_DBG_QT6_LIB}")
endif()

# ============================================================================
#  OUTPUT LOCATIONS
# ============================================================================
set_target_properties(ValkyrieDebugger PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/debugger"
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/debugger"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/debugger"
    FOLDER                   "tools/debugger")

# ============================================================================
#  INSTALL RULES
# ============================================================================
if(APPLE)
    install(TARGETS ValkyrieDebugger
        BUNDLE  DESTINATION "${CMAKE_INSTALL_PREFIX}/tools/debugger")
else()
    install(TARGETS ValkyrieDebugger
        RUNTIME DESTINATION "tools/debugger")
endif()

# ============================================================================
#  SUMMARY
# ============================================================================
message(STATUS "")
message(STATUS "[Debugger] ──────────────────────────────────────")
message(STATUS "[Debugger]  Target    : ValkyrieDebugger")
message(STATUS "[Debugger]  Platform  : ${_DBG_PLATFORM}  ${_DBG_ARCH}")
message(STATUS "[Debugger]  Qt6       : ${Qt6_VERSION}  (${Qt6_DIR})")
message(STATUS "[Debugger]  C++       : ${CMAKE_CXX_STANDARD}")
if(APPLE)
    message(STATUS "[Debugger]  macOS min : ${CMAKE_OSX_DEPLOYMENT_TARGET}")
endif()
if(WIN32)
    message(STATUS "[Debugger]  WinVer    : ${_DBG_PLATFORM}  (${CMAKE_SYSTEM_VERSION})")
endif()
message(STATUS "[Debugger] ──────────────────────────────────────")
message(STATUS "")
