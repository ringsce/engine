cmake_minimum_required(VERSION 3.21 FATAL_ERROR)

# =============================================================================
#  ENGINE — Root CMakeLists.txt
#  Supported platforms:
#    macOS 11+          (Apple Silicon arm64, Intel x86_64, Universal)
#    Windows 7+         (x86_64)
#    Windows on ARM     (ARM64 / ARMv7, Win10+ for ARM64, Win8+ for ARMv7)aa
#    Linux AMD64        (x86_64)
#    Linux ARM64        (aarch64 — desktop, server, Raspberry Pi 4/5 64-bit)
# =============================================================================

# ── Architecture detection (after project, using host fallback) ───────────────
# CMAKE_SYSTEM_PROCESSOR may be empty before project() on some generators.
# We resolve it here using CMAKE_HOST_SYSTEM_PROCESSOR as fallback so the
# detection always works.  On Apple Silicon the native value is "arm64".
# ARCH_AARCH64 covers both "arm64" (Apple) and "aarch64" (Linux/Windows).
# Default on Apple hardware is arm64 (Apple Silicon) — override with
#   cmake -DCMAKE_OSX_ARCHITECTURES=x86_64 ..  for Intel.
macro(detect_architecture)
    # Resolve processor string: prefer CMAKE_SYSTEM_PROCESSOR, fall back to host
    if(CMAKE_SYSTEM_PROCESSOR AND NOT CMAKE_SYSTEM_PROCESSOR STREQUAL "")
        set(_PROC "${CMAKE_SYSTEM_PROCESSOR}")
    else()
        set(_PROC "${CMAKE_HOST_SYSTEM_PROCESSOR}")
    endif()

    # On macOS with no explicit arch, default to arm64 (Apple Silicon)
    if(APPLE AND (_PROC STREQUAL "" OR _PROC STREQUAL "arm64"))
        if(NOT DEFINED CMAKE_OSX_ARCHITECTURES OR CMAKE_OSX_ARCHITECTURES STREQUAL "")
            set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "macOS target arch" FORCE)
        endif()
        if(CMAKE_OSX_ARCHITECTURES MATCHES "arm64" AND NOT CMAKE_OSX_ARCHITECTURES MATCHES "x86_64")
            set(_PROC "arm64")
        elseif(CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64")
            set(_PROC "x86_64")
        endif()
    endif()

    if(_PROC MATCHES "^(x86_64|AMD64|amd64)$")
        set(ARCH_AMD64    TRUE)
        set(ARCH_AARCH64  FALSE)
        set(ARCH_ARMV7    FALSE)
        set(ARCH_NAME     "x86_64")
    elseif(_PROC MATCHES "^(aarch64|arm64|ARM64)$")
        set(ARCH_AMD64    FALSE)
        set(ARCH_AARCH64  TRUE)
        set(ARCH_ARMV7    FALSE)
        set(ARCH_NAME     "arm64")
    elseif(_PROC MATCHES "^(armv7|armv7l|arm|ARM)$")
        set(ARCH_AMD64    FALSE)
        set(ARCH_AARCH64  FALSE)
        set(ARCH_ARMV7    TRUE)
        set(ARCH_NAME     "armv7")
    else()
        set(ARCH_AMD64    FALSE)
        set(ARCH_AARCH64  FALSE)
        set(ARCH_ARMV7    FALSE)
        set(ARCH_NAME     "${_PROC}")
        if(NOT _PROC STREQUAL "")
            message(WARNING "Unknown architecture: ${_PROC}")
        endif()
    endif()
endmacro()

# ── Compiler selection BEFORE project() ───────────────────────────────────────
# Setting CMAKE_C_COMPILER after project() causes CMake to invalidate its
# cache and re-run configure indefinitely.  We detect and lock the compiler
# here, then project() seals the choice.

if(APPLE)
    # macOS / iOS: always use Apple Clang
    find_program(_CLANG   clang   PATHS /usr/bin /Library/Developer/CommandLineTools/usr/bin)
    find_program(_CLANGXX clang++ PATHS /usr/bin /Library/Developer/CommandLineTools/usr/bin)
    if(_CLANG)
        set(CMAKE_C_COMPILER   "${_CLANG}"   CACHE STRING "C compiler"   FORCE)
    endif()
    if(_CLANGXX)
        set(CMAKE_CXX_COMPILER "${_CLANGXX}" CACHE STRING "C++ compiler" FORCE)
    endif()

elseif(WIN32)
    # Windows: prefer MSVC (via VS generator); only override if Clang is forced
    if(DEFINED FORCE_CLANG_WINDOWS)
        find_program(_CLANG   clang   PATHS "C:/Program Files/LLVM/bin")
        find_program(_CLANGXX clang++ PATHS "C:/Program Files/LLVM/bin")
        if(_CLANG)
            set(CMAKE_C_COMPILER   "${_CLANG}"   CACHE STRING "" FORCE)
            set(CMAKE_CXX_COMPILER "${_CLANGXX}" CACHE STRING "" FORCE)
        endif()
    endif()

elseif(UNIX AND NOT APPLE)
    # Linux: prefer Clang when cross-compiling for ARM, otherwise let CMake choose
    if(ARCH_AARCH64 AND NOT CMAKE_CROSSCOMPILING)
        find_program(_CLANG   clang)
        find_program(_CLANGXX clang++)
        if(_CLANG AND _CLANGXX)
            set(CMAKE_C_COMPILER   "${_CLANG}"   CACHE STRING "" FORCE)
            set(CMAKE_CXX_COMPILER "${_CLANGXX}" CACHE STRING "" FORCE)
        endif()
    endif()
endif()

# ── Project declaration ───────────────────────────────────────────────────────
if(NOT DEFINED APP_NAME)
    set(APP_NAME Engine)
endif()
project(${APP_NAME} LANGUAGES C CXX)
include(FetchContent)

# ── Packaging options ─────────────────────────────────────────────────────────
# Enable at configure time, then run cpack (or the appimage target) to produce
# the package.  Each generator enforces its own minimum OS/distro version.
#
#   cmake -DBUILD_DEB=ON ..      → .deb  (Debian 12+ / Bookworm)
#   cmake -DBUILD_RPM=ON ..      → .rpm  (Fedora 42+ or RHEL 9+)
#   cmake -DBUILD_APPIMAGE=ON .. → .AppImage (Linux aarch64 and AMD64)
# ─────────────────────────────────────────────────────────────────────────────
option(BUILD_DEB      "Build a .deb package  (Debian 12+ required)"        OFF)
option(BUILD_RPM      "Build an .rpm package (Fedora 42+ / RHEL required)" OFF)
option(BUILD_APPIMAGE "Build an AppImage     (Linux aarch64 / AMD64)"      OFF)

# Detect architecture now — CMAKE_SYSTEM_PROCESSOR is populated after project()
detect_architecture()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ── Platform flags (propagated to all subprojects via parent scope) ────────────
set(IS_IOS           FALSE)
set(IS_MACOS         TRUE)
set(IS_WINDOWS       FALSE)
set(IS_WINDOWS_ARM   FALSE)
set(IS_LINUX_AMD64   FALSE)
set(IS_LINUX_ARM64   FALSE)
set(IS_ANBERNIC      FALSE)
set(IS_ANDROID       FALSE)
set(IS_DESKTOP_LINUX FALSE)
set(IS_GNU_HURD      FALSE)   # GNU/Hurd with GNU Mach microkernel

# ── Linux distro flags ────────────────────────────────────────────────────────
set(IS_DEBIAN         FALSE)
set(IS_DEBIAN_12_PLUS FALSE)
set(DEBIAN_VERSION    0)
set(IS_FEDORA         FALSE)
set(IS_FEDORA_42_PLUS FALSE)
set(FEDORA_VERSION    0)
set(IS_RHEL           FALSE)   # RHEL / CentOS Stream / Rocky / AlmaLinux
set(RHEL_VERSION      0)

# =============================================================================
#  PLATFORM DETECTION
# =============================================================================

# ── iOS ───────────────────────────────────────────────────────────────────────
if(APPLE AND CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(IS_IOS TRUE)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "18.0" CACHE STRING "")
    set(CMAKE_OSX_ARCHITECTURES "arm64"    CACHE STRING "")
    add_compile_definitions(IOS_BUILD)
    message(STATUS "Platform        iOS 18+  arm64")

# ── macOS 11+ ─────────────────────────────────────────────────────────────────
elseif(APPLE)
    # Darwin kernel versions: 20.x = macOS 11, 21.x = 12, 22.x = 13 …
    if(CMAKE_SYSTEM_VERSION VERSION_LESS "20.0.0")
        message(FATAL_ERROR
            "macOS 11 (Big Sur) or later is required.\n"
            "Detected Darwin kernel: ${CMAKE_SYSTEM_VERSION}\n"
            "Upgrade macOS or use -DCMAKE_SYSTEM_VERSION to override.")
    endif()
    set(IS_MACOS TRUE)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "")

    # Map Darwin kernel → human-readable macOS version
    if(CMAKE_SYSTEM_VERSION VERSION_GREATER_EQUAL "23.0.0")
        set(MACOS_NAME "macOS 14 Sonoma")
    elseif(CMAKE_SYSTEM_VERSION VERSION_GREATER_EQUAL "22.0.0")
        set(MACOS_NAME "macOS 13 Ventura")
    elseif(CMAKE_SYSTEM_VERSION VERSION_GREATER_EQUAL "21.0.0")
        set(MACOS_NAME "macOS 12 Monterey")
    else()
        set(MACOS_NAME "macOS 11 Big Sur")
    endif()

    # Architecture — Apple Silicon (default), Intel, or Universal Binary
    # Default is arm64 (Apple Silicon). To build for Intel:
    #   cmake -DCMAKE_OSX_ARCHITECTURES=x86_64 ..
    # To build a Universal Binary:
    #   cmake -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" ..
    if(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64;x86_64" OR
       CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64;arm64")
        set(MACOS_ARCH_LABEL "Universal (arm64 + x86_64)")
        set(ARCH_AARCH64 TRUE)
        set(ARCH_AMD64   FALSE)
        set(ARCH_NAME    "universal")
    elseif(CMAKE_OSX_ARCHITECTURES STREQUAL "x86_64")
        set(MACOS_ARCH_LABEL "Intel (x86_64)")
        set(ARCH_AMD64   TRUE)
        set(ARCH_AARCH64 FALSE)
        set(ARCH_NAME    "x86_64")
    else()
        # Default: Apple Silicon arm64
        set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "macOS target arch" FORCE)
        set(MACOS_ARCH_LABEL "Apple Silicon (arm64)")
        set(ARCH_AARCH64 TRUE)
        set(ARCH_AMD64   FALSE)
        set(ARCH_NAME    "arm64")
    endif()

    # Verify Clang is usable and report its version
    execute_process(
        COMMAND ${CMAKE_C_COMPILER} --version
        OUTPUT_VARIABLE _CLANG_VER_OUT
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" CLANG_VERSION "${_CLANG_VER_OUT}")
    if(CLANG_VERSION VERSION_LESS "12.0.0")
        message(WARNING
            "Clang 12+ recommended for macOS 11+ (found ${CLANG_VERSION}).\n"
            "Install Xcode Command Line Tools: xcode-select --install")
    endif()

    add_compile_definitions(MACOS_BUILD)
    message(STATUS "Platform        ${MACOS_NAME}  ${MACOS_ARCH_LABEL}")
    message(STATUS "Clang           ${CLANG_VERSION}  (${CMAKE_C_COMPILER})")
    message(STATUS "Deployment      macOS ${CMAKE_OSX_DEPLOYMENT_TARGET}+")
    set(_DEPLOY_TARGET "${CMAKE_OSX_DEPLOYMENT_TARGET}")

# ── Windows ───────────────────────────────────────────────────────────────────
elseif(WIN32)
    set(IS_WINDOWS TRUE)

    # Parse CMAKE_SYSTEM_VERSION: "6.1" = Win7, "10.0" = Win10/11
    string(REPLACE "." ";" _WIN_VER_PARTS "${CMAKE_SYSTEM_VERSION}")
    list(GET _WIN_VER_PARTS 0 WIN_VER_MAJOR)
    list(GET _WIN_VER_PARTS 1 WIN_VER_MINOR)

    if(WIN_VER_MAJOR LESS 6 OR
       (WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR LESS 1))
        message(FATAL_ERROR
            "Windows 7 (6.1) or later is required.\n"
            "Detected: ${CMAKE_SYSTEM_VERSION}")
    endif()

    # Human-readable name
    if(WIN_VER_MAJOR EQUAL 10)
        set(WIN_NAME "Windows 10/11")
    elseif(WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR EQUAL 3)
        set(WIN_NAME "Windows 8.1")
    elseif(WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR EQUAL 2)
        set(WIN_NAME "Windows 8")
    else()
        set(WIN_NAME "Windows 7")
    endif()

    # Set WinAPI surface level (_WIN32_WINNT):
    #   0x0601 = Win7  |  0x0602 = Win8  |  0x0A00 = Win10
    add_compile_definitions(
        _WIN32_WINNT=0x0601   # minimum: Windows 7 API
        WIN32_LEAN_AND_MEAN
        NOMINMAX
        WINDOWS_BUILD)

    # ── Windows on ARM ────────────────────────────────────────────────────────
    if(ARCH_AARCH64 OR ARCH_ARMV7)
        set(IS_WINDOWS_ARM TRUE)

        # ARM64 needs Windows 10+
        if(ARCH_AARCH64 AND WIN_VER_MAJOR LESS 10)
            message(FATAL_ERROR
                "Windows ARM64 requires Windows 10 or later.\n"
                "Detected: ${WIN_NAME}")
        endif()
        # ARMv7 needs Windows 8+
        if(ARCH_ARMV7 AND WIN_VER_MAJOR EQUAL 6 AND WIN_VER_MINOR LESS 2)
            message(FATAL_ERROR
                "Windows ARM32 requires Windows 8 or later.\n"
                "Detected: ${WIN_NAME}")
        endif()

        # Prefer MSVC ARM toolchain; fall back to Clang with explicit ARM target
        if(MSVC)
            message(STATUS "Platform        ${WIN_NAME} on ARM  (${ARCH_NAME})")
            message(STATUS "Compiler        MSVC ${MSVC_VERSION}  [ARM target]")
        else()
            find_program(_WIN_CLANG clang)
            if(_WIN_CLANG)
                if(ARCH_AARCH64)
                    set(_WIN_ARM_TARGET "aarch64-pc-windows-msvc")
                else()
                    set(_WIN_ARM_TARGET "armv7-pc-windows-msvc")
                endif()
                add_compile_options("--target=${_WIN_ARM_TARGET}")
                add_link_options("--target=${_WIN_ARM_TARGET}")
                message(STATUS "Platform        ${WIN_NAME} on ARM  (${ARCH_NAME})")
                message(STATUS "Compiler        Clang  --target=${_WIN_ARM_TARGET}")
            else()
                message(FATAL_ERROR
                    "No compiler found for Windows on ARM.\n"
                    "Install Visual Studio with ARM/ARM64 build tools,\n"
                    "or LLVM/Clang from https://releases.llvm.org/")
            endif()
        endif()

        add_compile_definitions(WINDOWS_ARM_BUILD)

    else()
        # ── Windows x86_64 ────────────────────────────────────────────────────
        if(MSVC)
            message(STATUS "Platform        ${WIN_NAME}  x86_64")
            message(STATUS "Compiler        MSVC ${MSVC_VERSION}")
        else()
            find_program(_WIN_CLANG clang)
            if(_WIN_CLANG)
                execute_process(COMMAND ${_WIN_CLANG} --version
                    OUTPUT_VARIABLE _WCV OUTPUT_STRIP_TRAILING_WHITESPACE)
                string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" _WCV "${_WCV}")
                message(STATUS "Platform        ${WIN_NAME}  x86_64")
                message(STATUS "Compiler        Clang ${_WCV}")
            else()
                message(STATUS "Platform        ${WIN_NAME}  x86_64")
                message(STATUS "Compiler        ${CMAKE_CXX_COMPILER_ID} (default)")
            endif()
        endif()
        add_compile_definitions(WINDOWS_AMD64_BUILD)
    endif()

# ── Linux ─────────────────────────────────────────────────────────────────────
elseif(UNIX AND NOT APPLE)
    # Detect Anbernic handheld (Rockchip ARM SoC running Linux)
    set(_DT_MODEL     "/sys/firmware/devicetree/base/model")
    set(_DT_COMPAT    "/sys/firmware/devicetree/base/compatible")
    set(_ANBERNIC_PAT "anbernic|rg[0-9]|rockchip,rk35")

    if(EXISTS "${_DT_MODEL}")
        file(READ "${_DT_MODEL}" _DEV_MODEL)
        string(TOLOWER "${_DEV_MODEL}" _DEV_MODEL_LC)
    endif()
    if(EXISTS "${_DT_COMPAT}")
        file(READ "${_DT_COMPAT}" _DEV_COMPAT)
        string(TOLOWER "${_DEV_COMPAT}" _DEV_COMPAT_LC)
    endif()

    if((_DEV_MODEL_LC MATCHES "${_ANBERNIC_PAT}") OR
       (_DEV_COMPAT_LC MATCHES "${_ANBERNIC_PAT}"))
        set(IS_ANBERNIC TRUE)
        set(IS_LINUX_ARM64 TRUE)
        set(IS_DESKTOP_LINUX FALSE)
        add_compile_definitions(ANBERNIC_BUILD LINUX_ARM64_BUILD)
        # Cortex-A55 is the common Anbernic SoC CPU
        add_compile_options(-march=armv8-a -mtune=cortex-a55)
        message(STATUS "Platform        Anbernic handheld  (Linux ARM64 / Rockchip)")

    elseif(ARCH_AARCH64)
        set(IS_LINUX_ARM64 TRUE)
        set(IS_DESKTOP_LINUX TRUE)
        add_compile_definitions(LINUX_ARM64_BUILD)
        message(STATUS "Platform        Linux  aarch64 (ARM64)")

        # Report available compilers
        find_program(_GCC   gcc)
        find_program(_CLANG clang)
        if(CMAKE_C_COMPILER MATCHES "clang")
            execute_process(COMMAND ${CMAKE_C_COMPILER} --version
                OUTPUT_VARIABLE _CV OUTPUT_STRIP_TRAILING_WHITESPACE)
            string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" _CV "${_CV}")
            message(STATUS "Compiler        Clang ${_CV}  (${CMAKE_C_COMPILER})")
        elseif(_GCC)
            execute_process(COMMAND ${_GCC} --version
                OUTPUT_VARIABLE _GV OUTPUT_STRIP_TRAILING_WHITESPACE)
            string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" _GV "${_GV}")
            message(STATUS "Compiler        GCC ${_GV}  (${_GCC})")
        endif()

    elseif(ARCH_AMD64)
        set(IS_LINUX_AMD64 TRUE)
        set(IS_DESKTOP_LINUX TRUE)
        add_compile_definitions(LINUX_AMD64_BUILD)
        message(STATUS "Platform        Linux  x86_64 (AMD64)")

        find_program(_GCC   gcc)
        find_program(_CLANG clang)
        if(CMAKE_C_COMPILER MATCHES "clang")
            execute_process(COMMAND ${CMAKE_C_COMPILER} --version
                OUTPUT_VARIABLE _CV OUTPUT_STRIP_TRAILING_WHITESPACE)
            string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" _CV "${_CV}")
            message(STATUS "Compiler        Clang ${_CV}  (${CMAKE_C_COMPILER})")
        elseif(_GCC)
            execute_process(COMMAND ${_GCC} --version
                OUTPUT_VARIABLE _GV OUTPUT_STRIP_TRAILING_WHITESPACE)
            string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" _GV "${_GV}")
            message(STATUS "Compiler        GCC ${_GV}  (${_GCC})")
        endif()

    else()
        set(IS_DESKTOP_LINUX TRUE)
        add_compile_definitions(LINUX_BUILD)
        message(STATUS "Platform        Linux  ${ARCH_NAME}")
        message(WARNING "Architecture '${ARCH_NAME}' is not officially supported")
    endif()

    if(NOT IS_ANBERNIC AND NOT IS_LINUX_AMD64 AND NOT IS_LINUX_ARM64)
        # Fallback check for compiler availability
        find_program(_GCC gcc)
        find_program(_CLANG clang)
        if(NOT _GCC AND NOT _CLANG)
            message(FATAL_ERROR
                "No C/C++ compiler found.\n"
                "Ubuntu/Debian:  sudo apt install build-essential clang\n"
                "Fedora/RHEL:    sudo dnf install gcc-c++ clang\n"
                "Arch:           sudo pacman -S base-devel clang")
        endif()
    endif()

    # ── Linux distro detection (from /etc/os-release) ─────────────────────────
    # Sets IS_DEBIAN / IS_FEDORA / IS_RHEL and their version numbers.
    # Used by the packaging section below to gate DEB / RPM / AppImage targets.
    # ─────────────────────────────────────────────────────────────────────────
    if(EXISTS "/etc/os-release")
        file(READ "/etc/os-release" _OS_RELEASE)

        # ── Debian (exact match — excludes Ubuntu and other derivatives) ──────
        if(_OS_RELEASE MATCHES "(^|\n)ID=debian(\n|$)")
            set(IS_DEBIAN TRUE)
            string(REGEX MATCH "VERSION_ID=\"([0-9]+)\"" _ "${_OS_RELEASE}")
            set(DEBIAN_VERSION "${CMAKE_MATCH_1}")
            if(DEBIAN_VERSION GREATER_EQUAL 12)
                set(IS_DEBIAN_12_PLUS TRUE)
                message(STATUS "Distro          Debian ${DEBIAN_VERSION} (Bookworm+)  — .deb available")
            else()
                message(STATUS "Distro          Debian ${DEBIAN_VERSION}  (upgrade to 12+ for .deb)")
            endif()

        # ── Fedora ───────────────────────────────────────────────────────────
        elseif(_OS_RELEASE MATCHES "(^|\n)ID=fedora(\n|$)")
            set(IS_FEDORA TRUE)
            string(REGEX MATCH "VERSION_ID=([0-9]+)" _ "${_OS_RELEASE}")
            set(FEDORA_VERSION "${CMAKE_MATCH_1}")
            if(FEDORA_VERSION GREATER_EQUAL 42)
                set(IS_FEDORA_42_PLUS TRUE)
                message(STATUS "Distro          Fedora ${FEDORA_VERSION} (42+)  — .rpm available")
            else()
                message(STATUS "Distro          Fedora ${FEDORA_VERSION}  (upgrade to 42+ for .rpm)")
            endif()

        # ── RHEL / CentOS Stream / Rocky Linux / AlmaLinux ───────────────────
        elseif(_OS_RELEASE MATCHES "ID_LIKE=[^\n]*rhel" OR
               _OS_RELEASE MATCHES "(^|\n)ID=rhel(\n|$)"  OR
               _OS_RELEASE MATCHES "(^|\n)ID=centos(\n|$)" OR
               _OS_RELEASE MATCHES "(^|\n)ID=rocky(\n|$)"  OR
               _OS_RELEASE MATCHES "(^|\n)ID=almalinux(\n|$)")
            set(IS_RHEL TRUE)
            string(REGEX MATCH "VERSION_ID=\"([0-9]+)" _ "${_OS_RELEASE}")
            set(RHEL_VERSION "${CMAKE_MATCH_1}")
            message(STATUS "Distro          RHEL-compatible ${RHEL_VERSION}  — .rpm available")

        else()
            # Generic Linux — AppImage still works
            string(REGEX MATCH "(^|\n)ID=([a-z_-]+)" _ "${_OS_RELEASE}")
            message(STATUS "Distro          ${CMAKE_MATCH_2}  (generic Linux)")
        endif()
    endif()

# ── Android (NDK cross-compile) ───────────────────────────────────────────────
# Activated when CMake is invoked with the Android NDK toolchain file:
#   cmake .. -DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK/build/cmake/android.toolchain.cmake \
#            -DANDROID_ABI=arm64-v8a \
#            -DANDROID_PLATFORM=android-24
elseif(CMAKE_SYSTEM_NAME STREQUAL "Android")
    set(IS_ANDROID TRUE)

    # Require NDK toolchain variables that the NDK toolchain file sets
    if(NOT DEFINED ANDROID_ABI)
        message(FATAL_ERROR
            "ANDROID_ABI not set.\n"
            "Pass -DANDROID_ABI=arm64-v8a (or armeabi-v7a / x86_64)")
    endif()
    if(NOT DEFINED ANDROID_PLATFORM)
        set(ANDROID_PLATFORM "android-24")
        message(STATUS "[Android] ANDROID_PLATFORM not set — defaulting to android-24 (Android 7.0)")
    endif()

    # Map ABI → architecture flags
    if(ANDROID_ABI STREQUAL "arm64-v8a")
        set(ARCH_AARCH64 TRUE)
        set(ARCH_NAME    "arm64-v8a")
        add_compile_definitions(ANDROID_ARM64)
    elseif(ANDROID_ABI STREQUAL "armeabi-v7a")
        set(ARCH_ARMV7   TRUE)
        set(ARCH_NAME    "armeabi-v7a")
        add_compile_definitions(ANDROID_ARMV7)
        add_compile_options(-mfpu=neon)
    elseif(ANDROID_ABI STREQUAL "x86_64")
        set(ARCH_AMD64   TRUE)
        set(ARCH_NAME    "x86_64")
        add_compile_definitions(ANDROID_X86_64)
    elseif(ANDROID_ABI STREQUAL "x86")
        set(ARCH_NAME    "x86")
        add_compile_definitions(ANDROID_X86)
    else()
        message(WARNING "[Android] Unknown ABI: ${ANDROID_ABI}")
        set(ARCH_NAME "${ANDROID_ABI}")
    endif()

    add_compile_definitions(
        ANDROID_BUILD
        ANDROID
        __ANDROID__
        GL_GLEXT_PROTOTYPES)

    # Validate NDK path
    if(NOT DEFINED ANDROID_NDK OR NOT EXISTS "${ANDROID_NDK}")
        message(FATAL_ERROR
            "ANDROID_NDK not set or not found.\n"
            "Install Android NDK via Android Studio or:\n"
            "  sdkmanager 'ndk;25.2.9519653'\n"
            "Then pass: -DANDROID_NDK=/path/to/ndk")
    endif()

    # Extract NDK version from source.properties
    set(_NDK_PROPS "${ANDROID_NDK}/source.properties")
    if(EXISTS "${_NDK_PROPS}")
        file(STRINGS "${_NDK_PROPS}" _NDK_REV REGEX "Pkg.Revision")
        string(REGEX MATCH "([0-9]+\\.[0-9]+\\.[0-9]+)" NDK_VERSION "${_NDK_REV}")
    endif()

    message(STATUS "Platform        Android  ${ANDROID_ABI}  (API ${ANDROID_PLATFORM})")
    if(NDK_VERSION)
        message(STATUS "NDK             ${NDK_VERSION}  (${ANDROID_NDK})")
    else()
        message(STATUS "NDK             ${ANDROID_NDK}")
    endif()

# ── GNU/Hurd — GNU Mach microkernel (AMD64 and aarch64) ──────────────────────
# Triggered when CMAKE_SYSTEM_NAME is "GNU" (the official CMake ID for Hurd).
# Cross-compile by passing:
#   cmake .. -DCMAKE_SYSTEM_NAME=GNU \
#            -DCMAKE_C_COMPILER=x86_64-gnu-gcc \
#            -DCMAKE_SYSROOT=/cross/x86_64-gnu
elseif(CMAKE_SYSTEM_NAME STREQUAL "GNU")
    set(IS_GNU_HURD TRUE)
    add_compile_definitions(GNU_HURD_BUILD MACH_MICROKERNEL _GNU_SOURCE)

    if(ARCH_AARCH64)
        set(IS_LINUX_ARM64 TRUE)
        add_compile_definitions(HURD_AARCH64)
        message(STATUS "Platform        GNU/Hurd  aarch64  (experimental)")
    elseif(ARCH_AMD64)
        set(IS_LINUX_AMD64 TRUE)
        add_compile_definitions(HURD_AMD64)
        message(STATUS "Platform        GNU/Hurd  x86_64")
    else()
        message(WARNING "[GNU/Hurd] Unknown arch ${ARCH_NAME} — proceeding anyway")
    endif()

else()
    message(FATAL_ERROR
        "Unsupported platform: ${CMAKE_SYSTEM_NAME} / ${ARCH_NAME}\n"
        "Supported:\n"
        "  macOS 11+          (arm64, x86_64, Universal)\n"
        "  iOS 18+            (arm64)\n"
        "  Android            (arm64-v8a, armeabi-v7a, x86_64)\n"
        "  Windows 7+         (x86_64)\n"
        "  Windows on ARM     (ARM64 requires Win10+, ARMv7 requires Win8+)\n"
        "  Linux AMD64        (x86_64)\n"
        "  Linux ARM64        (aarch64)\n"
        "  GNU/Hurd           (x86_64, aarch64)")
endif()

# ── GNU Mach headers + library ────────────────────────────────────────────────
# Searched on all platforms so cross-compilation into a Hurd sysroot works
# from macOS, Linux, or Windows.  On a native GNU/Hurd system the headers
# are in the standard /usr/include path.
#
# Override at configure time:
#   cmake .. -DMACH_INCLUDE_DIR=/cross/x86_64-gnu/usr/include
#            -DMACH_LIBRARY=/cross/x86_64-gnu/usr/lib/libmach.a
# ─────────────────────────────────────────────────────────────────────────────
set(GNU_MACH_FOUND FALSE)

find_path(MACH_INCLUDE_DIR mach/mach.h
    HINTS
        /usr/include                              # native GNU/Hurd
        /usr/local/include
        "${CMAKE_SYSROOT}/usr/include"            # cross-compile sysroot
        "/cross/x86_64-gnu/usr/include"           # typical Hurd cross paths
        "/cross/i386-gnu/usr/include"
        "/cross/aarch64-gnu/usr/include"
        "$ENV{HURD_SYSROOT}/usr/include"
        "$ENV{HURD_CROSS}/usr/include"
    DOC "GNU Mach include directory (must contain mach/mach.h)"
)

if(MACH_INCLUDE_DIR)
    set(GNU_MACH_FOUND TRUE)
    message(STATUS "GNU Mach        headers: ${MACH_INCLUDE_DIR}")
    set(GNU_MACH_INCLUDE_DIR "${MACH_INCLUDE_DIR}"
        CACHE PATH "GNU Mach include directory" FORCE)

    # Optional: libmach / libmachuser for linking
    find_library(MACH_LIBRARY
        NAMES mach machuser libmach
        HINTS
            /usr/lib /usr/local/lib
            "${CMAKE_SYSROOT}/usr/lib"
            "/cross/x86_64-gnu/usr/lib"
            "/cross/aarch64-gnu/usr/lib"
            "$ENV{HURD_SYSROOT}/usr/lib"
        DOC "GNU Mach library"
    )
    if(MACH_LIBRARY)
        message(STATUS "GNU Mach        library: ${MACH_LIBRARY}")
    else()
        message(STATUS "GNU Mach        library: not found (headers-only)")
    endif()

    # Architecture-specific Mach status
    if(ARCH_AMD64)
        message(STATUS "GNU Mach        target arch: x86_64  (full support)")
    elseif(ARCH_AARCH64)
        message(STATUS "GNU Mach        target arch: aarch64 (experimental)")
    endif()
else()
    if(IS_GNU_HURD)
        # Running on Hurd natively — headers are required
        message(FATAL_ERROR
            "GNU/Hurd detected but mach/mach.h not found.\n"
            "Install: apt install gnumach-dev hurd-dev\n"
            "Or set:  cmake .. -DMACH_INCLUDE_DIR=/usr/include")
    else()
        message(STATUS "GNU Mach        not found (non-Hurd build — OK)")
    endif()
endif()

# ── FreePascal 3.2.2 ──────────────────────────────────────────────────────────
find_program(FPC_EXECUTABLE NAMES fpc fpc3
    HINTS /usr/local/bin /opt/homebrew/bin /usr/bin
          "$ENV{HOME}/fpc/bin"
          "C:/fpc/3.2.2/bin"
          "C:/lazarus/fpc/3.2.2/bin")

if(NOT FPC_EXECUTABLE)
    message(WARNING "FreePascal (fpc) not found.\nDownload: https://www.freepascal.org/download.html")
else()
    execute_process(COMMAND ${FPC_EXECUTABLE} -iV
        OUTPUT_VARIABLE FPC_VERSION OUTPUT_STRIP_TRAILING_WHITESPACE)
    if(NOT FPC_VERSION VERSION_EQUAL "3.2.2")
        message(WARNING "FreePascal 3.2.2 required — found ${FPC_VERSION}  (${FPC_EXECUTABLE})")
    else()
        message(STATUS "FreePascal      ${FPC_VERSION}  (${FPC_EXECUTABLE})")
    endif()
    set(FPC_VERSION_STRING "${FPC_VERSION}" CACHE STRING "FreePascal version" FORCE)
endif()

# ── Lazarus IDE ───────────────────────────────────────────────────────────────
find_program(LAZBUILD_EXECUTABLE NAMES lazbuild lazbuild3
    HINTS /usr/local/bin /opt/homebrew/bin
          /Applications/Lazarus
          "$ENV{HOME}/lazarus"
          "C:/lazarus")

if(NOT LAZBUILD_EXECUTABLE)
    message(WARNING "Lazarus (lazbuild) not found.\nDownload: https://www.lazarus-ide.org")
else()
    execute_process(COMMAND ${LAZBUILD_EXECUTABLE} --version
        OUTPUT_VARIABLE _LV OUTPUT_STRIP_TRAILING_WHITESPACE)
    string(REGEX MATCH "([0-9]+\\.[0-9]+(\\.[0-9]+)?)" _LM "${_LV}")
    set(LAZARUS_VERSION "${CMAKE_MATCH_1}")
    message(STATUS "Lazarus         ${LAZARUS_VERSION}  (${LAZBUILD_EXECUTABLE})")
    set(LAZARUS_VERSION_STRING "${LAZARUS_VERSION}" CACHE STRING "Lazarus version" FORCE)
endif()

# =============================================================================
#  PACKAGING  —  DEB · RPM · AppImage
# =============================================================================
# Each generator is gated behind a BUILD_* option AND a distro/OS check.
# All three share the same CPACK_PACKAGE_* metadata.
# ─────────────────────────────────────────────────────────────────────────────

if(BUILD_DEB OR BUILD_RPM OR BUILD_APPIMAGE)
    # ── Shared metadata ───────────────────────────────────────────────────────
    set(CPACK_PACKAGE_NAME              "${APP_NAME}")
    set(CPACK_PACKAGE_VERSION           "1.0.0")
    set(CPACK_PACKAGE_CONTACT           "RingsCE <dev@ringsce.com>")
    set(CPACK_PACKAGE_DESCRIPTION_SUMMARY
        "Valkyrie — RingsCE cross-platform RPG engine")
    set(CPACK_PACKAGE_DESCRIPTION
        "A cross-platform RPG engine supporting macOS, Windows, Linux, iOS, and Android.")
    set(CPACK_RESOURCE_FILE_LICENSE     "${CMAKE_SOURCE_DIR}/LICENSE")
    set(CPACK_PACKAGING_INSTALL_PREFIX  "/usr")

    # Map ARCH_NAME to the packaging arch strings used by each format
    if(ARCH_NAME STREQUAL "x86_64")
        set(_PKG_ARCH_DEB  "amd64")
        set(_PKG_ARCH_RPM  "x86_64")
        set(_PKG_ARCH_AI   "x86_64")
    elseif(ARCH_NAME STREQUAL "arm64")
        set(_PKG_ARCH_DEB  "arm64")
        set(_PKG_ARCH_RPM  "aarch64")
        set(_PKG_ARCH_AI   "aarch64")
    else()
        set(_PKG_ARCH_DEB  "${ARCH_NAME}")
        set(_PKG_ARCH_RPM  "${ARCH_NAME}")
        set(_PKG_ARCH_AI   "${ARCH_NAME}")
    endif()
endif()

# ── DEB (.deb — Debian 12 / Bookworm or later) ───────────────────────────────
if(BUILD_DEB)
    if(NOT IS_DEBIAN_12_PLUS)
        message(WARNING
            "BUILD_DEB=ON but Debian 12+ (Bookworm) was not detected.\n"
            "  IS_DEBIAN=${IS_DEBIAN}  version=${DEBIAN_VERSION}\n"
            "  .deb generation skipped — run on Debian 12+ or Debian Trixie.")
    elseif(NOT (IS_LINUX_AMD64 OR IS_LINUX_ARM64))
        message(WARNING "BUILD_DEB=ON but no supported Linux arch detected — skipped.")
    else()
        list(APPEND CPACK_GENERATOR "DEB")

        set(CPACK_DEBIAN_PACKAGE_ARCHITECTURE  "${_PKG_ARCH_DEB}")
        set(CPACK_DEBIAN_PACKAGE_MAINTAINER    "${CPACK_PACKAGE_CONTACT}")
        set(CPACK_DEBIAN_PACKAGE_SECTION       "games")
        set(CPACK_DEBIAN_PACKAGE_PRIORITY      "optional")
        set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS     ON)   # auto-resolve remaining deps
        set(CPACK_DEBIAN_PACKAGE_DEPENDS
            "libsdl2-2.0-0 (>= 2.0.0), libvulkan1, libx11-6")
        set(CPACK_PACKAGE_FILE_NAME
            "${APP_NAME}-${CPACK_PACKAGE_VERSION}-debian${DEBIAN_VERSION}-${_PKG_ARCH_DEB}")

        message(STATUS "Packaging       .deb  ${CPACK_PACKAGE_FILE_NAME}.deb")
        message(STATUS "                arch=${_PKG_ARCH_DEB}")
        message(STATUS "                Build: cmake --build . && cpack -G DEB")
    endif()
endif()

# ── RPM (.rpm — Fedora 42+ or RHEL 9+) ──────────────────────────────────────
if(BUILD_RPM)
    if(NOT IS_FEDORA_42_PLUS AND NOT IS_RHEL)
        message(WARNING
            "BUILD_RPM=ON but Fedora 42+ or RHEL was not detected.\n"
            "  IS_FEDORA=${IS_FEDORA} (${FEDORA_VERSION})  IS_RHEL=${IS_RHEL}\n"
            "  .rpm generation skipped.")
    elseif(NOT (IS_LINUX_AMD64 OR IS_LINUX_ARM64))
        message(WARNING "BUILD_RPM=ON but no supported Linux arch detected — skipped.")
    else()
        list(APPEND CPACK_GENERATOR "RPM")

        set(CPACK_RPM_PACKAGE_ARCHITECTURE  "${_PKG_ARCH_RPM}")
        set(CPACK_RPM_PACKAGE_LICENSE       "GPLv3")
        set(CPACK_RPM_PACKAGE_GROUP         "Amusements/Games")
        set(CPACK_RPM_PACKAGE_REQUIRES      "SDL2 >= 2.0, vulkan-loader, libX11")
        set(CPACK_RPM_PACKAGE_AUTOREQ       ON)    # auto-detect remaining deps
        if(IS_FEDORA)
            set(CPACK_PACKAGE_FILE_NAME
                "${APP_NAME}-${CPACK_PACKAGE_VERSION}-fedora${FEDORA_VERSION}-${_PKG_ARCH_RPM}")
        else()
            set(CPACK_PACKAGE_FILE_NAME
                "${APP_NAME}-${CPACK_PACKAGE_VERSION}-rhel${RHEL_VERSION}-${_PKG_ARCH_RPM}")
        endif()

        message(STATUS "Packaging       .rpm  ${CPACK_PACKAGE_FILE_NAME}.rpm")
        message(STATUS "                arch=${_PKG_ARCH_RPM}")
        message(STATUS "                Build: cmake --build . && cpack -G RPM")
    endif()
endif()

# ── AppImage (Linux aarch64 and AMD64) ───────────────────────────────────────
# Requires linuxdeploy (+ linuxdeploy-plugin-appimage) on PATH, or pointed to
# via LINUXDEPLOY_EXECUTABLE.  Download from:
#   https://github.com/linuxdeploy/linuxdeploy/releases
# ─────────────────────────────────────────────────────────────────────────────
if(BUILD_APPIMAGE)
    if(NOT (UNIX AND NOT APPLE))
        message(WARNING "BUILD_APPIMAGE=ON is only supported on Linux — skipped.")
    elseif(NOT (IS_LINUX_AMD64 OR IS_LINUX_ARM64))
        message(WARNING "BUILD_APPIMAGE=ON but no supported Linux arch (AMD64/aarch64) — skipped.")
    else()
        # Locate linuxdeploy — honour an override variable first
        if(NOT DEFINED LINUXDEPLOY_EXECUTABLE OR NOT EXISTS "${LINUXDEPLOY_EXECUTABLE}")
            find_program(LINUXDEPLOY_EXECUTABLE
                NAMES
                    linuxdeploy-${_PKG_ARCH_AI}.AppImage
                    linuxdeploy
                PATHS
                    "${CMAKE_SOURCE_DIR}/tools"
                    "${CMAKE_BINARY_DIR}"
                    "$ENV{HOME}/.local/bin"
                    /usr/local/bin /usr/bin)
        endif()

        if(NOT LINUXDEPLOY_EXECUTABLE)
            message(WARNING
                "BUILD_APPIMAGE=ON but linuxdeploy was not found.\n"
                "Download linuxdeploy-${_PKG_ARCH_AI}.AppImage from:\n"
                "  https://github.com/linuxdeploy/linuxdeploy/releases\n"
                "Then place it on PATH or pass -DLINUXDEPLOY_EXECUTABLE=/path/to/it\n"
                "AppImage target will be registered but will fail at build time.")
        else()
            message(STATUS "linuxdeploy     ${LINUXDEPLOY_EXECUTABLE}")
        endif()

        set(_AI_NAME "${APP_NAME}-${CPACK_PACKAGE_VERSION}-${_PKG_ARCH_AI}.AppImage")

        # Icon: prefer a .png in the source tree
        set(_AI_ICON "")
        foreach(_ic
            "${CMAKE_SOURCE_DIR}/resources/${APP_NAME}.png"
            "${CMAKE_SOURCE_DIR}/${APP_NAME}.png"
            "${CMAKE_SOURCE_DIR}/icon.png")
            if(EXISTS "${_ic}")
                set(_AI_ICON "${_ic}")
                break()
            endif()
        endforeach()

        # Desktop file path (generated below if missing)
        set(_AI_DESKTOP "${CMAKE_BINARY_DIR}/${APP_NAME}.desktop")
        if(NOT EXISTS "${CMAKE_SOURCE_DIR}/${APP_NAME}.desktop")
            file(WRITE "${_AI_DESKTOP}"
                "[Desktop Entry]\n"
                "Name=${APP_NAME}\n"
                "Exec=${APP_NAME}\n"
                "Icon=${APP_NAME}\n"
                "Type=Application\n"
                "Categories=Game;\n"
                "Comment=${CPACK_PACKAGE_DESCRIPTION_SUMMARY}\n")
        else()
            set(_AI_DESKTOP "${CMAKE_SOURCE_DIR}/${APP_NAME}.desktop")
        endif()

        # Build the AppImage as a custom target (runs after the main build)
        set(_AI_ARGS
            --appdir "${CMAKE_BINARY_DIR}/AppDir"
            --executable "$<TARGET_FILE:${APP_NAME}>"
            --desktop-file "${_AI_DESKTOP}"
            --output appimage)
        if(_AI_ICON)
            list(APPEND _AI_ARGS --icon-file "${_AI_ICON}")
        endif()

        add_custom_target(appimage
            COMMAND ${CMAKE_COMMAND} -E make_directory
                "${CMAKE_BINARY_DIR}/AppDir/usr/bin"
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "$<TARGET_FILE:${APP_NAME}>"
                "${CMAKE_BINARY_DIR}/AppDir/usr/bin/"
            COMMAND ${LINUXDEPLOY_EXECUTABLE} ${_AI_ARGS}
            COMMAND ${CMAKE_COMMAND} -E rename
                "${CMAKE_BINARY_DIR}/${APP_NAME}*.AppImage"
                "${CMAKE_BINARY_DIR}/${_AI_NAME}"
            WORKING_DIRECTORY "${CMAKE_BINARY_DIR}"
            COMMENT "Building AppImage: ${_AI_NAME}"
            VERBATIM)

        message(STATUS "Packaging       AppImage  ${_AI_NAME}")
        message(STATUS "                arch=${_PKG_ARCH_AI}")
        message(STATUS "                Build: cmake --build . --target appimage")
    endif()
endif()

# Activate CPack only when at least one CPack generator was selected
if(CPACK_GENERATOR)
    include(CPack)
endif()

# ── Configure summary ─────────────────────────────────────────────────────────
message(STATUS "")
message(STATUS "╔══════════════════════════════════════════════╗")
message(STATUS "║           Engine  —  Build Summary           ║")
message(STATUS "╠══════════════════════════════════════════════╣")
message(STATUS "║  CMake        ${CMAKE_VERSION}")
message(STATUS "║  System       ${CMAKE_SYSTEM_NAME}  ${ARCH_NAME}")
message(STATUS "║  Compiler     ${CMAKE_CXX_COMPILER_ID}  ${CMAKE_CXX_COMPILER}")
if(FPC_EXECUTABLE)
    message(STATUS "║  FreePascal   ${FPC_VERSION_STRING}")
else()
    message(STATUS "║  FreePascal   NOT FOUND")
endif()
if(LAZBUILD_EXECUTABLE)
    message(STATUS "║  Lazarus      ${LAZARUS_VERSION_STRING}")
else()
    message(STATUS "║  Lazarus      NOT FOUND")
endif()
message(STATUS "║")
message(STATUS "║  IS_MACOS         = ${IS_MACOS}")
message(STATUS "║  IS_IOS           = ${IS_IOS}")
message(STATUS "║  IS_ANDROID       = ${IS_ANDROID}")
message(STATUS "║  IS_WINDOWS       = ${IS_WINDOWS}")
message(STATUS "║  IS_WINDOWS_ARM   = ${IS_WINDOWS_ARM}")
message(STATUS "║  IS_LINUX_AMD64   = ${IS_LINUX_AMD64}")
message(STATUS "║  IS_LINUX_ARM64   = ${IS_LINUX_ARM64}")
message(STATUS "║  IS_GNU_HURD      = ${IS_GNU_HURD}")
message(STATUS "║  IS_ANBERNIC      = ${IS_ANBERNIC}")
message(STATUS "║")
if(GNU_MACH_FOUND)
    message(STATUS "║  GNU Mach hdrs    = ${MACH_INCLUDE_DIR}")
    if(MACH_LIBRARY)
        message(STATUS "║  GNU Mach lib     = ${MACH_LIBRARY}")
    else()
        message(STATUS "║  GNU Mach lib     = headers-only")
    endif()
else()
    message(STATUS "║  GNU Mach         = not found")
endif()
message(STATUS "║")
# ── Distro / packaging rows (Linux only) ─────────────────────────────────────
if(UNIX AND NOT APPLE)
    if(IS_DEBIAN)
        message(STATUS "║  Distro           = Debian ${DEBIAN_VERSION}  (12+=${IS_DEBIAN_12_PLUS})")
    elseif(IS_FEDORA)
        message(STATUS "║  Distro           = Fedora ${FEDORA_VERSION}  (42+=${IS_FEDORA_42_PLUS})")
    elseif(IS_RHEL)
        message(STATUS "║  Distro           = RHEL-compatible ${RHEL_VERSION}")
    endif()
    if(BUILD_DEB AND IS_DEBIAN_12_PLUS)
        message(STATUS "║  .deb             = ${CPACK_PACKAGE_FILE_NAME}.deb")
    elseif(BUILD_DEB)
        message(STATUS "║  .deb             = skipped (Debian 12+ required)")
    endif()
    if(BUILD_RPM AND (IS_FEDORA_42_PLUS OR IS_RHEL))
        message(STATUS "║  .rpm             = ${CPACK_PACKAGE_FILE_NAME}.rpm")
    elseif(BUILD_RPM)
        message(STATUS "║  .rpm             = skipped (Fedora 42+ / RHEL required)")
    endif()
    if(BUILD_APPIMAGE)
        message(STATUS "║  AppImage         = ${_AI_NAME}")
        if(LINUXDEPLOY_EXECUTABLE)
            message(STATUS "║  linuxdeploy      = ${LINUXDEPLOY_EXECUTABLE}")
        else()
            message(STATUS "║  linuxdeploy      = NOT FOUND (install before building AppImage)")
        endif()
    endif()
endif()
message(STATUS "╚══════════════════════════════════════════════╝")
message(STATUS "")

# ── Subprojects ───────────────────────────────────────────────────────────────
# Unique binary dirs prevent the CMP0002 "target already exists" crash
# when two source dirs would otherwise share the same output folder.
add_subdirectory(sb_rpg        ${CMAKE_BINARY_DIR}/sb_rpg_bin)
add_subdirectory(ekron_ccg     ${CMAKE_BINARY_DIR}/ekron_ccg_bin)
add_subdirectory(ekron_rpg     ${CMAKE_BINARY_DIR}/ekron_rpg_bin)
add_subdirectory(ekron-realms  ${CMAKE_BINARY_DIR}/ekron_realms_bin)
