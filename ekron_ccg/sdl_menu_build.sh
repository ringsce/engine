#!/bin/bash

# Feeds a numbered choice into build_windows_macos.sh's interactive menu
# non-interactively. Exists as its own script (rather than an inline
# `echo N | ./build_windows_macos.sh` in a CMake COMMAND string) because
# embedding a shell pipe in a CMake add_custom_target COMMAND is fragile:
# the Makefile generator escapes the surrounding spaces but not the `|`
# itself, so it ends up as a real pipe at the generated-Makefile level
# instead of staying inside the intended `sh -c '...'` argument.
#
# Usage: ./sdl_menu_build.sh <choice 1-8>
#   1) macOS (native)              5) macOS (SDL3 standalone)
#   2) Windows x86_64              6) Linux ARM64 (SDL3)
#   3) Linux ARM64 (SDL2)          7) Windows ARM64 (SDL3)
#   4) Windows ARM64 (SDL2)        8) All platforms

set -e
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CHOICE="${1:?Usage: $0 <choice 1-8>}"
echo "$CHOICE" | ./build_windows_macos.sh
