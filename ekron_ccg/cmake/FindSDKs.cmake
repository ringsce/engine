# =============================================================================
#  FindSDKs.cmake
#  Auto-detects and auto-downloads SDKs for:
#    macOS  ·  iOS / iPhoneSimulator
#    Android NDK + sysroot  (auto-download on Debian 12+ / Fedora 42+ / RHEL)
#    Linux glibc sysroots  ·  Windows MinGW sysroots
#
#  Options (set with -D at cmake configure time):
#    DOWNLOAD_ANDROID_SDK  ON|OFF  (default ON) — fetch SDK when not found
#    ANDROID_SDK_ROOT      PATH    — where to install / find the SDK
#    ANDROID_NDK_VERSION   STRING  — NDK version sdkmanager installs
# =============================================================================

# ── Guard against double-include ─────────────────────────────────────────────
# We intentionally do NOT use include_guard(GLOBAL) here.  Certain versions of
# CMake shipped by Guix have a bug where include_guard's internal return()
# leaves the parser's flow-control stack in a broken state, so any elseif()
# or endif() that follows in the calling file is flagged as "not properly
# nested".  A plain variable check is 100% reliable across all CMake versions.
if(DEFINED _FIND_SDKS_INCLUDED)
    return()
endif()
set(_FIND_SDKS_INCLUDED TRUE)

set(SDKS_FOUND TRUE)

# ── Options ───────────────────────────────────────────────────────────────────
option(DOWNLOAD_ANDROID_SDK
    "Download Android command-line tools + NDK when SDK is not found (Linux only)"
    ON)

if(NOT DEFINED ANDROID_SDK_ROOT OR ANDROID_SDK_ROOT STREQUAL "")
    set(ANDROID_SDK_ROOT "$ENV{HOME}/android-sdk"
        CACHE PATH "Android SDK install directory")
endif()

set(ANDROID_NDK_VERSION "26.3.11579264"
    CACHE STRING "Android NDK version installed via sdkmanager")

# Command-line tools download URL (Linux x86_64 host only).
# Check https://developer.android.com/studio#command-line-tools-only for updates.
set(_ANDROID_CMDLINE_TOOLS_URL
    "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
    CACHE STRING "URL for Android command-line tools ZIP")

# SHA-256 of the ZIP (leave empty to skip integrity check)
set(_ANDROID_CMDLINE_TOOLS_SHA256
    ""
    CACHE STRING "SHA-256 of the command-line tools ZIP")

# =============================================================================
#  HELPER FUNCTIONS
# =============================================================================

# Resolve a path to its real (canonical) form
function(normalize OUTPUT_VAR INPUT_PATH)
    file(REAL_PATH "${INPUT_PATH}" _RESOLVED)
    set(${OUTPUT_VAR} "${_RESOLVED}" PARENT_SCOPE)
endfunction()

# Install Java 17 + unzip via the distro package manager
function(sdk_install_prerequisites distro_id)
    if(distro_id STREQUAL "debian")
        message(STATUS "[AndroidSDK] apt: installing openjdk-17-jdk unzip wget curl ...")
        execute_process(
            COMMAND sudo apt-get install -y --no-install-recommends
                openjdk-17-jdk unzip wget curl
            RESULT_VARIABLE _RC)
        if(NOT _RC EQUAL 0)
            message(WARNING
                "[AndroidSDK] apt-get failed (rc=${_RC}).\n"
                "  Run manually: sudo apt install openjdk-17-jdk unzip")
        endif()
    elseif(distro_id STREQUAL "fedora")
        message(STATUS "[AndroidSDK] dnf: installing java-17-openjdk-devel unzip wget curl ...")
        execute_process(
            COMMAND sudo dnf install -y java-17-openjdk-devel unzip wget curl
            RESULT_VARIABLE _RC)
        if(NOT _RC EQUAL 0)
            message(WARNING
                "[AndroidSDK] dnf failed (rc=${_RC}).\n"
                "  Run manually: sudo dnf install java-17-openjdk-devel unzip")
        endif()
    elseif(distro_id STREQUAL "rhel")
        message(STATUS "[AndroidSDK] dnf: installing java-17-openjdk-devel unzip wget curl ...")
        execute_process(
            COMMAND sudo dnf install -y java-17-openjdk-devel unzip wget curl
            RESULT_VARIABLE _RC)
        if(NOT _RC EQUAL 0)
            message(WARNING
                "[AndroidSDK] dnf failed (rc=${_RC}).\n"
                "  Run manually: sudo dnf install java-17-openjdk-devel unzip")
        endif()
    endif()
endfunction()

# Download, extract, and bootstrap the Android SDK.
# On success, sets ANDROID_NDK in the PARENT scope.
function(sdk_download_and_install sdk_root ndk_version url sha)
    set(_ZIP    "${sdk_root}/cmdline-tools.zip")
    set(_LATEST "${sdk_root}/cmdline-tools/latest")

    # 1. Download ──────────────────────────────────────────────────────────────
    if(EXISTS "${_ZIP}")
        message(STATUS "[AndroidSDK] ZIP already present — skipping download.")
    else()
        message(STATUS "[AndroidSDK] Downloading: ${url}")
        if(sha AND NOT sha STREQUAL "")
            file(DOWNLOAD "${url}" "${_ZIP}"
                EXPECTED_HASH "SHA256=${sha}"
                SHOW_PROGRESS
                STATUS _DL_STATUS)
        else()
            file(DOWNLOAD "${url}" "${_ZIP}"
                SHOW_PROGRESS
                STATUS _DL_STATUS)
        endif()
        list(GET _DL_STATUS 0 _DL_RC)
        list(GET _DL_STATUS 1 _DL_MSG)
        if(NOT _DL_RC EQUAL 0)
            message(WARNING
                "[AndroidSDK] Download failed: ${_DL_MSG}\n"
                "  Download manually from:\n  ${url}\n"
                "  and save to: ${_ZIP}")
            return()
        endif()
        message(STATUS "[AndroidSDK] Download complete.")
    endif()

    # 2. Extract ───────────────────────────────────────────────────────────────
    if(EXISTS "${_LATEST}/bin/sdkmanager")
        message(STATUS "[AndroidSDK] Already extracted — skipping unzip.")
    else()
        message(STATUS "[AndroidSDK] Extracting ...")
        file(MAKE_DIRECTORY "${sdk_root}/cmdline-tools")
        execute_process(
            COMMAND ${CMAKE_COMMAND} -E tar xf "${_ZIP}"
            WORKING_DIRECTORY "${sdk_root}/cmdline-tools"
            RESULT_VARIABLE _UNZIP_RC)
        if(NOT _UNZIP_RC EQUAL 0)
            execute_process(
                COMMAND unzip -q "${_ZIP}" -d "${sdk_root}/cmdline-tools"
                RESULT_VARIABLE _UNZIP_RC2)
            if(NOT _UNZIP_RC2 EQUAL 0)
                message(WARNING
                    "[AndroidSDK] Extraction failed.\n"
                    "  Try: unzip ${_ZIP} -d ${sdk_root}/cmdline-tools")
                return()
            endif()
        endif()
        # sdkmanager expects tools at cmdline-tools/latest/
        set(_INNER "${sdk_root}/cmdline-tools/cmdline-tools")
        if(EXISTS "${_INNER}" AND NOT EXISTS "${_LATEST}")
            file(RENAME "${_INNER}" "${_LATEST}")
        endif()
    endif()

    set(_SDKMAN "${_LATEST}/bin/sdkmanager")
    if(NOT EXISTS "${_SDKMAN}")
        message(WARNING
            "[AndroidSDK] sdkmanager not found at ${_SDKMAN}.\n"
            "  Move the unpacked folder to ${_LATEST}/")
        return()
    endif()

    # 3. Accept licences ───────────────────────────────────────────────────────
    message(STATUS "[AndroidSDK] Accepting licences ...")
    execute_process(
        COMMAND sh -c "yes | \"${_SDKMAN}\" --sdk_root=\"${sdk_root}\" --licenses"
        OUTPUT_QUIET ERROR_QUIET)

    # 4. Install SDK components ────────────────────────────────────────────────
    foreach(_pkg
            "platform-tools"
            "build-tools;34.0.0"
            "platforms;android-34"
            "ndk;${ndk_version}")
        message(STATUS "[AndroidSDK] Installing: ${_pkg}")
        execute_process(
            COMMAND "${_SDKMAN}" "--sdk_root=${sdk_root}" "${_pkg}"
            RESULT_VARIABLE _PKG_RC)
        if(NOT _PKG_RC EQUAL 0)
            message(WARNING
                "[AndroidSDK] '${_pkg}' install failed (rc=${_PKG_RC}).\n"
                "  Run: ${_SDKMAN} --sdk_root=${sdk_root} \"${_pkg}\"")
        endif()
    endforeach()

    # 5. Expose NDK to caller ──────────────────────────────────────────────────
    set(_NDK_PATH "${sdk_root}/ndk/${ndk_version}")
    if(EXISTS "${_NDK_PATH}/source.properties")
        set(ANDROID_NDK "${_NDK_PATH}" PARENT_SCOPE)
        message(STATUS "[AndroidSDK] NDK ready: ${_NDK_PATH}")
    else()
        message(WARNING "[AndroidSDK] NDK not at ${_NDK_PATH} after install.")
    endif()
endfunction()

# =============================================================================
#  APPLE SDK DETECTION
# =============================================================================
if(APPLE)
    # macOS SDK
    execute_process(
        COMMAND xcrun --sdk macosx --show-sdk-path
        OUTPUT_VARIABLE _MACOS_SDK
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    if(EXISTS "${_MACOS_SDK}")
        normalize(MACOS_SDK "${_MACOS_SDK}")
    else()
        message(WARNING "[FindSDKs] macOS SDK not found — install Xcode or CLT.")
        set(SDKS_FOUND FALSE)
    endif()

    # iPhoneOS SDK
    execute_process(
        COMMAND xcrun --sdk iphoneos --show-sdk-path
        OUTPUT_VARIABLE _IOS_SDK
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    if(EXISTS "${_IOS_SDK}")
        normalize(IOS_SDK "${_IOS_SDK}")
    else()
        message(WARNING "[FindSDKs] iPhoneOS SDK not found.")
    endif()

    # iPhoneSimulator SDK
    execute_process(
        COMMAND xcrun --sdk iphonesimulator --show-sdk-path
        OUTPUT_VARIABLE _IOS_SIM_SDK
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET)
    if(EXISTS "${_IOS_SIM_SDK}")
        normalize(IOS_SIMULATOR_SDK "${_IOS_SIM_SDK}")
    else()
        message(WARNING "[FindSDKs] iPhoneSimulator SDK not found.")
    endif()
endif()

# =============================================================================
#  LINUX DISTRO DETECTION
# =============================================================================
set(_DISTRO_ID        "")
set(_DISTRO_OK        FALSE)
set(IS_DEBIAN         FALSE)
set(IS_DEBIAN_12_PLUS FALSE)
set(_DEBIAN_VERSION   0)
set(IS_FEDORA         FALSE)
set(IS_FEDORA_42_PLUS FALSE)
set(_FEDORA_VERSION   0)
set(IS_RHEL           FALSE)
set(_RHEL_VERSION     0)

if(UNIX AND NOT APPLE)
    if(EXISTS "/etc/os-release")
        file(READ "/etc/os-release" _OS_RELEASE)

        # Extract the distro ID (e.g. "debian", "fedora", "ubuntu")
        string(REGEX MATCH "(^|\n)ID=([a-z_A-Z-]+)" _ID_MATCH "${_OS_RELEASE}")
        set(_DISTRO_ID "${CMAKE_MATCH_2}")

        # Debian ───────────────────────────────────────────────────────────────
        if(_DISTRO_ID STREQUAL "debian")
            set(IS_DEBIAN TRUE)
            string(REGEX MATCH "VERSION_ID=\"([0-9]+)\"" _VM "${_OS_RELEASE}")
            set(_DEBIAN_VERSION "${CMAKE_MATCH_1}")
            if(_DEBIAN_VERSION GREATER_EQUAL 12)
                set(IS_DEBIAN_12_PLUS TRUE)
                set(_DISTRO_OK TRUE)
                message(STATUS
                    "[FindSDKs] Debian ${_DEBIAN_VERSION} detected — SDK auto-download available")
            else()
                message(STATUS
                    "[FindSDKs] Debian ${_DEBIAN_VERSION} — upgrade to 12+ for SDK auto-download")
            endif()

        # Fedora ───────────────────────────────────────────────────────────────
        elseif(_DISTRO_ID STREQUAL "fedora")
            set(IS_FEDORA TRUE)
            string(REGEX MATCH "VERSION_ID=([0-9]+)" _VM "${_OS_RELEASE}")
            set(_FEDORA_VERSION "${CMAKE_MATCH_1}")
            if(_FEDORA_VERSION GREATER_EQUAL 42)
                set(IS_FEDORA_42_PLUS TRUE)
                set(_DISTRO_OK TRUE)
                message(STATUS
                    "[FindSDKs] Fedora ${_FEDORA_VERSION} detected — SDK auto-download available")
            else()
                message(STATUS
                    "[FindSDKs] Fedora ${_FEDORA_VERSION} — upgrade to 42+ for SDK auto-download")
            endif()

        # RHEL / CentOS Stream / Rocky / AlmaLinux ────────────────────────────
        elseif(_DISTRO_ID STREQUAL "rhel"      OR
               _DISTRO_ID STREQUAL "centos"    OR
               _DISTRO_ID STREQUAL "rocky"     OR
               _DISTRO_ID STREQUAL "almalinux")
            set(IS_RHEL TRUE)
            set(_DISTRO_ID "rhel")
            string(REGEX MATCH "VERSION_ID=\"([0-9]+)" _VM "${_OS_RELEASE}")
            set(_RHEL_VERSION "${CMAKE_MATCH_1}")
            set(_DISTRO_OK TRUE)
            message(STATUS
                "[FindSDKs] RHEL-compatible ${_RHEL_VERSION} detected — SDK auto-download available")

        # RHEL-like via ID_LIKE ────────────────────────────────────────────────
        else()
            string(REGEX MATCH "ID_LIKE=.*rhel" _RHEL_LIKE "${_OS_RELEASE}")
            if(_RHEL_LIKE)
                set(IS_RHEL TRUE)
                set(_DISTRO_ID "rhel")
                string(REGEX MATCH "VERSION_ID=\"([0-9]+)" _VM "${_OS_RELEASE}")
                set(_RHEL_VERSION "${CMAKE_MATCH_1}")
                set(_DISTRO_OK TRUE)
                message(STATUS
                    "[FindSDKs] RHEL-like distro ${_RHEL_VERSION} — SDK auto-download available")
            else()
                message(STATUS
                    "[FindSDKs] Distro '${_DISTRO_ID}' — SDK auto-download not supported on this distro")
            endif()
        endif()

    else()
        message(STATUS "[FindSDKs] /etc/os-release not found — skipping distro detection")
    endif()
endif()

# =============================================================================
#  ANDROID NDK DETECTION + AUTO-DOWNLOAD
# =============================================================================

# 1. Search well-known locations ───────────────────────────────────────────────
set(ANDROID_NDK "")

set(_NDK_SEARCH_PATHS
    "$ENV{ANDROID_NDK_HOME}"
    "$ENV{ANDROID_NDK_ROOT}"
    "$ENV{ANDROID_HOME}/ndk-bundle"
    "$ENV{ANDROID_HOME}/ndk"
    "$ENV{ANDROID_SDK_ROOT}/ndk-bundle"
    "$ENV{ANDROID_SDK_ROOT}/ndk"
    "${ANDROID_SDK_ROOT}/ndk"
    "${ANDROID_SDK_ROOT}/ndk-bundle"
    "$ENV{HOME}/Library/Android/sdk/ndk"
    "$ENV{HOME}/Android/Sdk/ndk"
    "C:/Android/ndk"
    "C:/Android/sdk/ndk"
)

foreach(_spath IN LISTS _NDK_SEARCH_PATHS)
    if(ANDROID_NDK)
        break()
    endif()
    if(NOT _spath STREQUAL "" AND EXISTS "${_spath}")
        if(EXISTS "${_spath}/source.properties")
            normalize(ANDROID_NDK "${_spath}")
        else()
            file(GLOB _SUBDIRS "${_spath}/*")
            foreach(_sub IN LISTS _SUBDIRS)
                if(NOT ANDROID_NDK AND EXISTS "${_sub}/source.properties")
                    normalize(ANDROID_NDK "${_sub}")
                endif()
            endforeach()
        endif()
    endif()
endforeach()

# 2. Auto-download if not found ────────────────────────────────────────────────
# Use nested if statements instead of compound AND conditions to guarantee
# correct parsing across all CMake versions including those shipped by Guix.
if(NOT ANDROID_NDK)
    if(DOWNLOAD_ANDROID_SDK)
        if(_DISTRO_OK)
            # Announce which distro triggered the download
            if(IS_DEBIAN_12_PLUS)
                message(STATUS
                    "[AndroidSDK] NDK not found — starting download for Debian ${_DEBIAN_VERSION}")
            elseif(IS_FEDORA_42_PLUS)
                message(STATUS
                    "[AndroidSDK] NDK not found — starting download for Fedora ${_FEDORA_VERSION}")
            elseif(IS_RHEL)
                message(STATUS
                    "[AndroidSDK] NDK not found — starting download for RHEL ${_RHEL_VERSION}")
            endif()

            # Install Java + unzip
            sdk_install_prerequisites("${_DISTRO_ID}")

            # Verify Java is present (sdkmanager is a JVM application)
            find_program(_JAVA_EXE NAMES java)
            if(NOT _JAVA_EXE)
                message(WARNING
                    "[AndroidSDK] Java not found after prerequisite install.\n"
                    "  Debian:      sudo apt install openjdk-17-jdk\n"
                    "  Fedora/RHEL: sudo dnf install java-17-openjdk-devel\n"
                    "  SDK download aborted.")
            else()
                execute_process(
                    COMMAND "${_JAVA_EXE}" -version
                    ERROR_VARIABLE _JAVA_VER
                    ERROR_STRIP_TRAILING_WHITESPACE)
                message(STATUS "[AndroidSDK] Java: ${_JAVA_VER}")
                file(MAKE_DIRECTORY "${ANDROID_SDK_ROOT}")
                sdk_download_and_install(
                    "${ANDROID_SDK_ROOT}"
                    "${ANDROID_NDK_VERSION}"
                    "${_ANDROID_CMDLINE_TOOLS_URL}"
                    "${_ANDROID_CMDLINE_TOOLS_SHA256}")
            endif()

        else()
            # Supported option is ON but distro is not in the supported list
            if(UNIX AND NOT APPLE)
                message(STATUS
                    "[AndroidSDK] NDK not found. DOWNLOAD_ANDROID_SDK=ON but "
                    "'${_DISTRO_ID}' is not in the supported list.\n"
                    "  Supported: Debian 12+, Fedora 42+, RHEL/CentOS/Rocky/Alma\n"
                    "  Install manually: https://developer.android.com/ndk/downloads\n"
                    "  Then: cmake -DANDROID_NDK=/path/to/ndk ..")
            else()
                message(WARNING "[AndroidSDK] Android NDK not detected.")
            endif()
        endif()

    else()
        # DOWNLOAD_ANDROID_SDK is OFF
        message(STATUS
            "[AndroidSDK] NDK not detected and auto-download is OFF.\n"
            "  Enable:  cmake -DDOWNLOAD_ANDROID_SDK=ON ..\n"
            "  Or set:  cmake -DANDROID_NDK=/path/to/ndk ..")
    endif()
endif()

# 3. Derive sysroot from the located NDK ───────────────────────────────────────
if(ANDROID_NDK)
    if(APPLE)
        set(_NDK_HOST "darwin-x86_64")
    elseif(UNIX)
        set(_NDK_HOST "linux-x86_64")
    else()
        set(_NDK_HOST "windows-x86_64")
    endif()

    set(ANDROID_SYSROOT
        "${ANDROID_NDK}/toolchains/llvm/prebuilt/${_NDK_HOST}/sysroot")

    if(NOT EXISTS "${ANDROID_SYSROOT}")
        message(WARNING
            "[AndroidSDK] Sysroot missing: ${ANDROID_SYSROOT}\n"
            "  Check NDK at ${ANDROID_NDK}")
    endif()
else()
    message(WARNING "[AndroidSDK] Android NDK not found — Android builds will fail.")
endif()

# =============================================================================
#  LINUX GLIBC SYSROOTS
# =============================================================================
set(_LINUX_SYSROOT_CANDIDATES
    "${CMAKE_CURRENT_LIST_DIR}/../sysroots"
    "/usr/x86_64-linux-gnu"
    "/usr/aarch64-linux-gnu"
    "/usr/arm-linux-gnueabihf"
    "/opt/sysroots"
)

foreach(_dir IN LISTS _LINUX_SYSROOT_CANDIDATES)
    if(EXISTS "${_dir}/lib/x86_64-linux-gnu")
        set(LINUX_SYSROOT_AMD64 "${_dir}")
    endif()
    if(EXISTS "${_dir}/lib/aarch64-linux-gnu")
        set(LINUX_SYSROOT_ARM64 "${_dir}")
    endif()
    if(EXISTS "${_dir}/lib/arm-linux-gnueabihf")
        set(LINUX_SYSROOT_ARMHF "${_dir}")
    endif()
endforeach()

# =============================================================================
#  WINDOWS MINGW SYSROOTS
# =============================================================================
set(_MINGW_HINTS
    "C:/msys64/mingw64"
    "C:/msys64/mingw32"
    "C:/msys64/clang64"
    "C:/msys64/ucrt64"
    "/usr/local/mingw"
    "/opt/mingw-w64"
)

foreach(_mpath IN LISTS _MINGW_HINTS)
    if(NOT MINGW_SYSROOT AND EXISTS "${_mpath}/bin/gcc.exe")
        normalize(MINGW_SYSROOT "${_mpath}")
    endif()
endforeach()

# =============================================================================
#  SUMMARY
# =============================================================================
message(STATUS "")
message(STATUS "══════════  SDK Detection Summary  ══════════")
if(MACOS_SDK)
    message(STATUS "  macOS SDK         : ${MACOS_SDK}")
endif()
if(IOS_SDK)
    message(STATUS "  iOS SDK           : ${IOS_SDK}")
endif()
if(IOS_SIMULATOR_SDK)
    message(STATUS "  iOS Simulator     : ${IOS_SIMULATOR_SDK}")
endif()
if(ANDROID_NDK)
    message(STATUS "  Android NDK       : ${ANDROID_NDK}")
    message(STATUS "  Android Sysroot   : ${ANDROID_SYSROOT}")
else()
    message(STATUS "  Android NDK       : NOT FOUND")
    message(STATUS "  → cmake -DDOWNLOAD_ANDROID_SDK=ON -DANDROID_SDK_ROOT=~/android-sdk ..")
    message(STATUS "  → cmake -DANDROID_NDK=/path/to/ndk ..")
endif()
if(UNIX AND NOT APPLE)
    message(STATUS "  Distro            : ${_DISTRO_ID}")
    message(STATUS "  ANDROID_SDK_ROOT  : ${ANDROID_SDK_ROOT}")
    message(STATUS "  NDK version       : ${ANDROID_NDK_VERSION}")
endif()
if(LINUX_SYSROOT_AMD64)
    message(STATUS "  Linux x86_64      : ${LINUX_SYSROOT_AMD64}")
endif()
if(LINUX_SYSROOT_ARM64)
    message(STATUS "  Linux arm64       : ${LINUX_SYSROOT_ARM64}")
endif()
if(LINUX_SYSROOT_ARMHF)
    message(STATUS "  Linux armhf       : ${LINUX_SYSROOT_ARMHF}")
endif()
if(MINGW_SYSROOT)
    message(STATUS "  MinGW sysroot     : ${MINGW_SYSROOT}")
endif()
message(STATUS "═════════════════════════════════════════════")
message(STATUS "")
