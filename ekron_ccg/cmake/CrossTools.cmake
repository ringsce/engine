# ==========================================================
# Cross-compilation macros for FreePascal
#
# Generic helper, not what backs ccg_sdl's real per-platform targets (see
# the note in FindFPC.cmake) - kept for future cross-compile needs that
# require a sysroot/SDK path, which fpc_add_cross_target() doesn't support.
# ==========================================================

function(fpc_cross name CPU OS SYSROOT SDKPATH OUT_EXE)
    if(FPC_CROSS_EXECUTABLE)
        set(_compiler "${FPC_CROSS_EXECUTABLE}")
    else()
        set(_compiler "${FPC_EXECUTABLE}")
    endif()
    if(NOT _compiler)
        message(FATAL_ERROR "fpc_cross(${name}): no FPC_CROSS_EXECUTABLE or FPC_EXECUTABLE set - include(FindFPC) first")
    endif()

    set(CMD "${_compiler}")

    list(APPEND CMD
        -MObjFPC
        -Scghi
        -O2
        -XX
        -Xs
        -B
        -T${OS}
        -P${CPU}
    )

    # RTL/fcl unit paths for this target, if fpcupdeluxe has a prebuilt set
    # for it (see FindFPC.cmake) - without this, only project + SDL2 units
    # are searched and even System/Classes would fail to resolve.
    set(_target_units "${FPCUPDELUXE_ROOT}/fpc/units/${CPU}-${OS}")
    if(EXISTS "${_target_units}")
        list(APPEND CMD -Fu${_target_units})
    elseif(FPC_UNIT_PATHS)
        list(APPEND CMD -Fu${FPC_UNIT_PATHS})
    endif()

    list(APPEND CMD
        -Fu${CMAKE_CURRENT_SOURCE_DIR}/projects
        -Fu${CMAKE_CURRENT_SOURCE_DIR}/tools/SDL2-for-Pascal/units
        -Fl${SYSROOT}/usr/lib
        -k"-L${SYSROOT}/usr/lib"
        -o${OUT_EXE}
        ${CMAKE_CURRENT_SOURCE_DIR}/projects/${name}.lpr
    )

    if(SDKPATH)
        list(APPEND CMD -XR${SDKPATH})
    endif()

    add_custom_target(${name}_${OS}_${CPU}
        COMMAND ${CMD}
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        COMMENT "Cross-compiling ${name} for ${OS}-${CPU}"
    )
endfunction()
