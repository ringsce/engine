# ============================================================================
# Valkyrie Tools — Kayte Script Interpreter
# tools/kayte_lang/CMakeLists.txt
# ============================================================================

cmake_minimum_required(VERSION 3.16 FATAL_ERROR)
project(ValkyrieInterpreter LANGUAGES CXX)

# Inherit C++ standard from parent
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Qt automation — must be set per-directory if not inherited
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

# Interpreter requires Qt6 Widgets + Qml (QJSEngine lives in Qml module)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Qml)

# ── Sources ──────────────────────────────────────────────────────────────────
set(INTERPRETER_SOURCES
        main.cpp
        cli.cpp
        cli.h
        kaytearm64.cpp
        kaytearm64.h
        mathlib.cpp
        mathlib_dylib.cpp
        mathlib.h
        mathlib_dylib.h
)

# ── macOS: generate .icns into the BUILD tree ────────────────────────────────
#
#  Why build tree, not source tree?
#  CMake's MACOSX_PACKAGE_LOCATION only copies files it knows about at
#  add_executable() time. Files generated into CMAKE_CURRENT_BINARY_DIR
#  are tracked properly; source-tree files generated after configure are not.
#
if(APPLE)
    find_package(Python3 QUIET COMPONENTS Interpreter)

    set(MAKE_ICNS_SCRIPT  ${CMAKE_CURRENT_SOURCE_DIR}/res/make_icns.py)
    set(ICNS_OUT_DIR      ${CMAKE_CURRENT_BINARY_DIR}/res)
    set(INTERPRETER_ICNS     ${ICNS_OUT_DIR}/ValkyrieInterpreter.icns)

    if(Python3_FOUND AND EXISTS ${MAKE_ICNS_SCRIPT})

        # Ensure output dir exists at configure time
        file(MAKE_DIRECTORY ${ICNS_OUT_DIR})

        # ── Step 1: generate NOW at configure time (first cmake run) ──────
        if(NOT EXISTS ${DEBUGGER_ICNS})
            message(STATUS "  Generating ValkyrieInterpreter.icns...")
            execute_process(
                    COMMAND ${Python3_EXECUTABLE} ${MAKE_ICNS_SCRIPT} ${ICNS_OUT_DIR}
                    RESULT_VARIABLE _icns_rc
                    OUTPUT_VARIABLE _icns_out
                    ERROR_VARIABLE  _icns_err
                    ECHO_OUTPUT_VARIABLE
            )
            if(NOT _icns_rc EQUAL 0)
                message(WARNING
                        "make_icns.py failed — bundle will use default icon.\n"
                        "Error: ${_icns_err}")
            else()
                message(STATUS "  ✓ ValkyrieInterpreter.icns generated → ${INTERPRETER_ICNS}")
            endif()
        else()
            message(STATUS "  ✓ ValkyrieInterpreter.icns already up-to-date")
        endif()

        # ── Step 2: rebuild-time hook — reruns if make_icns.py changes ───
        add_custom_command(
                OUTPUT  ${INTERPRETER_ICNS}
                COMMAND ${Python3_EXECUTABLE} ${MAKE_ICNS_SCRIPT} ${ICNS_OUT_DIR}
                DEPENDS ${MAKE_ICNS_SCRIPT}
                COMMENT "Regenerating ValkyrieInterpreter.icns"
                VERBATIM
        )
        add_custom_target(GenerateInterpreterIcon ALL DEPENDS ${INTERPRETER_ICNS})

        # Mark file as generated so CMake doesn't complain it doesn't exist
        # at configure time on a totally clean build directory
        set_source_files_properties(${INTERPRETER_ICNS}
                PROPERTIES
                GENERATED                TRUE
                MACOSX_PACKAGE_LOCATION  Resources   # → Contents/Resources/
        )

        message(STATUS "  ✓ Icon will be bundled from: ${INTERPRETER_ICNS}")

    else()
        message(WARNING
                "Python3 or res/make_icns.py not found.\n"
                "Manually place ValkyrieInterpreter.icns in tools/kayte_lang/res/ "
                "and re-run cmake.")
        set(INTERPRETER_ICNS "")   # no icon
    endif()
endif()

# ── Executable ───────────────────────────────────────────────────────────────
if(WIN32)
    add_executable(ValkyrieInterpreter WIN32 ${INTERPRETER_SOURCES})

elseif(APPLE)
    # Always add INTERPRETER_ICNS to sources — if empty string, CMake ignores it.
    # GENERATED+MACOSX_PACKAGE_LOCATION were already set above.
    add_executable(ValkyrieInterpreter MACOSX_BUNDLE
            ${INTERPRETER_SOURCES}
            ${INTERPRETER_ICNS}        # empty if generation failed — safe to include
    )

    # Must depend on the generator target so the file exists before linking
    if(TARGET GenerateInterpreterIcon)
        add_dependencies(ValkyrieInterpreter GenerateInterpreterIcon)
    endif()

    set_target_properties(ValkyrieInterpreter PROPERTIES
            MACOSX_BUNDLE_BUNDLE_NAME           "Valkyrie Interpreter"
            MACOSX_BUNDLE_BUNDLE_VERSION        "1.0.0"
            MACOSX_BUNDLE_SHORT_VERSION_STRING  "1.0.0"
            # Must match the filename inside Contents/Resources/ exactly
            MACOSX_BUNDLE_ICON_FILE             "ValkyrieInterpreter.icns"
            INSTALL_RPATH                       "@executable_path/../Frameworks;@loader_path/../Frameworks"
            BUILD_WITH_INSTALL_RPATH            TRUE
    )

    # Copy icon explicitly as a POST_BUILD fallback (belt-and-suspenders)
    if(INTERPRETER_ICNS)
        add_custom_command(TARGET ValkyrieInterpreter POST_BUILD
                COMMAND ${CMAKE_COMMAND} -E make_directory
                $<TARGET_BUNDLE_CONTENT_DIR:ValkyrieInterpreter>/Resources
                COMMAND ${CMAKE_COMMAND} -E copy_if_different
                ${INTERPRETER_ICNS}
                $<TARGET_BUNDLE_CONTENT_DIR:ValkyrieDInterpreter>/Resources/ValkyrieInterpreter.icns
                COMMENT "Copying ValkyrieInterpreter.icns into bundle Resources/"
        )
    endif()

    # Ad-hoc codesign
    add_custom_command(TARGET ValkyrieInterpreter POST_BUILD
            COMMAND codesign --force --sign -
            $<TARGET_BUNDLE_DIR:ValkyrieInterpreter> 2>/dev/null || true
            COMMENT "Ad-hoc signing ValkyrieInterpreter.app"
    )

else()
    # Linux / Anbernic
    add_executable(ValkyrieInterpreter ${INTERPRETER_SOURCES})
endif()

# ── Includes ─────────────────────────────────────────────────────────────────
target_include_directories(ValkyrieInterpreter PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}
)

# ── Link Qt6 ─────────────────────────────────────────────────────────────────
target_link_libraries(ValkyrieInterpreter PRIVATE
        Qt6::Core
        Qt6::Gui
        Qt6::Widgets
        Qt6::Qml          # provides QJSEngine, QJSValue, QJSValueIterator
)

# ── Compile definitions ───────────────────────────────────────────────────────
# AFTER — remove QT_NO_KEYWORDS, keep only the tool marker
target_compile_definitions(ValkyrieInterpreter PRIVATE
        VALKYRIE_TOOL_INTERPRETER
)

# ── Output location — goes to build/tools/kayte_lang/ ──────────────────────────
set_target_properties(ValkyrieInterpreter PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/kayte_lang"
        ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/kayte_lang"
        LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/tools/kayte_lang"
)

# ── IDE folder grouping (VS / CLion / Qt Creator) ────────────────────────────
set_target_properties(ValkyrieInterpreter PROPERTIES
        FOLDER "tools/kayte_lang"
)

# ── Install rules ─────────────────────────────────────────────────────────────
if(APPLE)
    install(TARGETS ValkyrieDebugger
            BUNDLE  DESTINATION "${CMAKE_INSTALL_PREFIX}/tools/kayte_lang"
    )
elseif(WIN32)
    install(TARGETS ValkyrieDebugger
            RUNTIME DESTINATION "tools/kayte_lang"
    )
else()
    install(TARGETS ValkyrieDebugger
            RUNTIME DESTINATION "tools/kayte_lang"
    )
endif()

# ── Summary ──────────────────────────────────────────────────────────────────
message(STATUS "  ✓ tools/kayte_lang  → ValkyrieInterpreter (Qt6 Kayte Script Interpreter)")