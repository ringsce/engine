# ==========================================================
# Cross-compilation macros for FreePascal
# ==========================================================

function(fpc_cross name CPU OS SYSROOT SDKPATH OUT_EXE)
    set(CMD ${FPC_COMPILER})

    list(APPEND CMD
        -MObjFPC
        -Scghi
        -O2
        -XX
        -Xs
        -B
        -T${OS}
        -P${CPU}
        -Fu${CMAKE_CURRENT_SOURCE_DIR}/Projects
        -Fu${CMAKE_CURRENT_SOURCE_DIR}/Projects/SDL2-for-Pascal/units
        -Fl${SYSROOT}/usr/lib
        -k"-L${SYSROOT}/usr/lib"
        -o${OUT_EXE}
        ${CMAKE_CURRENT_SOURCE_DIR}/Projects/${name}.lpr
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
