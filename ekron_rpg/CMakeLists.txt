cmake_minimum_required(VERSION 3.21 FATAL_ERROR)
project(EkronRPG)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# ── All paths relative to this subproject's directory ─────────────────────────
# CMAKE_CURRENT_SOURCE_DIR resolves inside ekron_rpg/ whether this is built
# standalone or via add_subdirectory() from the engine root.
set(EKRON_DIR ${CMAKE_CURRENT_SOURCE_DIR})

# ── macOS deployment target ───────────────────────────────────────────────────
if(APPLE AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0")
endif()

# ── Source files ──────────────────────────────────────────────────────────────
set(SOURCES
    ${EKRON_DIR}/game_utils.cpp
    ${EKRON_DIR}/src/ai.cpp
    ${EKRON_DIR}/src/api.cpp
    ${EKRON_DIR}/src/camera.cpp
    ${EKRON_DIR}/src/commands.cpp
    ${EKRON_DIR}/src/credits.cpp
    ${EKRON_DIR}/src/gamepad.cpp
    ${EKRON_DIR}/main.cpp
    ${EKRON_DIR}/srv/serverRegistration.cpp
)

set(HEADERS
    ${EKRON_DIR}/game_utils.h
    ${EKRON_DIR}/src/ai.h
    ${EKRON_DIR}/src/api.h
    ${EKRON_DIR}/src/commands.h
    ${EKRON_DIR}/src/gamepad.h
)

# ── SDL3 → SDL2 fallback ──────────────────────────────────────────────────────
find_path(SDL3_INCLUDE_DIR SDL3/SDL.h
    PATHS /usr/include /opt/homebrew/include /usr/local/include)
find_library(SDL3_LIBRARY NAMES SDL3
    PATHS /usr/lib /opt/homebrew/lib /usr/local/lib)

if(SDL3_INCLUDE_DIR AND SDL3_LIBRARY)
    message(STATUS "[ekron_rpg] Using SDL3")
    include_directories(${SDL3_INCLUDE_DIR})
    list(APPEND EKRON_LIBS ${SDL3_LIBRARY})
else()
    message(STATUS "[ekron_rpg] SDL3 not found — falling back to SDL2")
    find_package(SDL2 REQUIRED)
    include_directories(${SDL2_INCLUDE_DIRS})
    list(APPEND EKRON_LIBS ${SDL2_LIBRARIES})
endif()

# ── Platform libraries ────────────────────────────────────────────────────────
if(WIN32)
    add_definitions(-DWINDOWS)
    find_path(DIRECTX9_INCLUDE_DIR d3d9.h
        PATHS "C:/Program Files (x86)/Microsoft DirectX SDK/Include"
              "C:/DXSDK/Include")
    find_library(DIRECTX9_LIBRARY d3d9
        PATHS "C:/Program Files (x86)/Microsoft DirectX SDK/Lib/x86"
              "C:/DXSDK/Lib/x86")
    find_library(DIRECTX9_D3DX_LIBRARY d3dx9
        PATHS "C:/Program Files (x86)/Microsoft DirectX SDK/Lib/x86"
              "C:/DXSDK/Lib/x86")
    if(DIRECTX9_INCLUDE_DIR AND DIRECTX9_LIBRARY)
        message(STATUS "[ekron_rpg] DirectX 9 found")
        include_directories(${DIRECTX9_INCLUDE_DIR})
        list(APPEND EKRON_LIBS ${DIRECTX9_LIBRARY} ${DIRECTX9_D3DX_LIBRARY})
    else()
        message(WARNING "[ekron_rpg] DirectX 9 not found")
    endif()

elseif(APPLE)
    include_directories(/opt/homebrew/include /opt/homebrew/include/SDL3)
    link_directories(/opt/homebrew/lib)
    list(APPEND EKRON_LIBS OpenGL Metal QuartzCore)

elseif(CMAKE_SYSTEM_NAME STREQUAL "Android")
    add_definitions(-DGL_ES)
    list(APPEND EKRON_LIBS GLESv2 EGL)

elseif(UNIX AND NOT APPLE)
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64")
        add_definitions(-DLINUX_ARM64)
        include_directories(/usr/include/SDL3)
        link_directories(/usr/lib/aarch64-linux-gnu)
    else()
        add_definitions(-DLINUX_AMD64)
        include_directories(/usr/include/SDL3)
        link_directories(/usr/lib/x86_64-linux-gnu)
    endif()
    list(APPEND EKRON_LIBS GL EGL)
endif()

# ── Executable ────────────────────────────────────────────────────────────────
# Target name = EkronRPG (matches project name).
# The old name "SamuraiBabel" clashed with sb_rpg's target of the same name,
# causing CMake error CMP0002 (duplicate target names are global).
if(NOT TARGET EkronRPG)
    add_executable(EkronRPG ${SOURCES} ${HEADERS})
    target_link_libraries(EkronRPG PRIVATE ${EKRON_LIBS})
    message(STATUS "[ekron_rpg] Target: EkronRPG")
else()
    message(STATUS "[ekron_rpg] Target EkronRPG already defined — skipping")
endif()
