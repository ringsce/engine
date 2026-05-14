# ============================================================================
# srv/serverlist — SDL Server List Browser (static library)
#
# Included by the root CMakeLists.txt via add_subdirectory().
# Builds as a static lib and is linked into the main Valkyrie target.
#
# The window is opened at runtime by calling ServerList_Open() from anywhere
# in the engine; the recommended trigger is Numpad * (SDLK_KP_MULTIPLY).
# ============================================================================
cmake_minimum_required(VERSION 3.16)

# ─── Library target ───────────────────────────────────────────────────────────
add_library(ServerList STATIC
        src/main.cpp
        src/serverlist.h
)

# Public include so the parent can #include "serverlist.h"
target_include_directories(ServerList PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})

# ─── C++ standard (inherit or enforce) ───────────────────────────────────────
target_compile_features(ServerList PRIVATE cxx_std_17)

# ─── SDL2 / SDL3  (re-use whatever the parent already resolved) ───────────────
if(USE_SDL3)
    target_compile_definitions(ServerList PUBLIC USE_SDL3)

    if(TARGET SDL3::SDL3)
        target_link_libraries(ServerList PUBLIC SDL3::SDL3)
    elseif(SDL3_LIBRARIES)
        target_include_directories(ServerList PUBLIC ${SDL3_INCLUDE_DIRS})
        target_link_libraries(ServerList PUBLIC ${SDL3_LIBRARIES})
    else()
        message(WARNING "ServerList: SDL3 target not found — ensure SDL3 is located before add_subdirectory")
    endif()

    # SDL3_ttf (optional but recommended for text rendering)
    if(TARGET SDL3_ttf::SDL3_ttf)
        target_link_libraries(ServerList PUBLIC SDL3_ttf::SDL3_ttf)
    elseif(SDL3_TTF_LIBRARIES)
        target_include_directories(ServerList PUBLIC ${SDL3_TTF_INCLUDE_DIRS})
        target_link_libraries(ServerList PUBLIC ${SDL3_TTF_LIBRARIES})
    else()
        message(STATUS "ServerList: SDL3_ttf not found — text will use SDL_Surface fallback")
        target_compile_definitions(ServerList PRIVATE SL_NO_TTF)
    endif()

else()
    # SDL2
    if(TARGET SDL2::SDL2)
        target_link_libraries(ServerList PUBLIC SDL2::SDL2)
    elseif(SDL2_LIBRARIES)
        target_include_directories(ServerList PUBLIC ${SDL2_INCLUDE_DIRS})
        target_link_libraries(ServerList PUBLIC ${SDL2_LIBRARIES})
    else()
        message(WARNING "ServerList: SDL2 target not found — ensure SDL2 is located before add_subdirectory")
    endif()

    # SDL2_ttf (optional)
    if(TARGET SDL2_ttf::SDL2_ttf)
        target_link_libraries(ServerList PUBLIC SDL2_ttf::SDL2_ttf)
    elseif(SDL2_TTF_LIBRARIES)
        target_include_directories(ServerList PUBLIC ${SDL2_TTF_INCLUDE_DIRS})
        target_link_libraries(ServerList PUBLIC ${SDL2_TTF_LIBRARIES})
    else()
        # Try pkg-config as last resort
        find_package(PkgConfig QUIET)
        if(PKG_CONFIG_FOUND)
            pkg_check_modules(SDL2_TTF QUIET SDL2_ttf)
            if(SDL2_TTF_FOUND)
                target_include_directories(ServerList PUBLIC ${SDL2_TTF_INCLUDE_DIRS})
                target_link_libraries(ServerList PUBLIC ${SDL2_TTF_LIBRARIES})
            else()
                message(STATUS "ServerList: SDL2_ttf not found via pkg-config — text disabled")
                target_compile_definitions(ServerList PRIVATE SL_NO_TTF)
            endif()
        else()
            message(STATUS "ServerList: SDL2_ttf not found — text will use SDL_Surface fallback")
            target_compile_definitions(ServerList PRIVATE SL_NO_TTF)
        endif()
    endif()
endif()

# ─── Platform threads (for the detached window thread) ───────────────────────
find_package(Threads REQUIRED)
target_link_libraries(ServerList PRIVATE Threads::Threads)

# ─── IDE folder ──────────────────────────────────────────────────────────────
set_target_properties(ServerList PROPERTIES FOLDER "Tools")

message(STATUS "    - srv/serverlist  (ServerList static lib)")