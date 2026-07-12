#!/bin/bash
# Cross-compile ref_gl2 (OpenGL 2.1 + GLSL renderer) for Windows aarch64
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
UNITS=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-win64/rtl
FD=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin
MINGW=/Users/pedro/fpcupdeluxe/cross/llvm-mingw/bin
MINGWLIB=/Users/pedro/fpcupdeluxe/cross/llvm-mingw/aarch64-w64-mingw32/lib
CROSS_LIB=/Users/pedro/fpcupdeluxe/cross/lib/aarch64-win64
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build/win-aarch64
UNITDIR=/Users/pedro/Projects/engine/ekron-realms/build/win-aarch64/refgl2-units
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"
mkdir -p "$UNITDIR"

"$FPC" \
  -Twin64 \
  -Mdelphi \
  -Fu"$UNITS" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu/Users/pedro/fpcupdeluxe/fpcsrc/packages/opengl/src \
  -Fu"game/Jedi" \
  -Fu"game/qcommon" \
  -Fu"game" \
  -Fu"engine/client" \
  -Fu"engine/kayte" \
  -Fu"game/server" \
  -Fu"game/vulkan" \
  -Fu"sys/win" \
  -Fu"game/ref_gl2" \
  -Fu"." \
  -Fi"game/Jedi" \
  -Fi"game/qcommon" \
  -Fi"game" \
  -Fi"engine/client" \
  -Fi"game/server" \
  -Fi"game/ref_gl2" \
  -FD"$FD" \
  -XP"aarch64-w64-mingw32-" \
  -FD"$MINGW" \
  -Fl"$MINGWLIB" \
  -Fl"$CROSS_LIB" \
  -k-lmsvcrt \
  -k-lucrt \
  -FU"$UNITDIR" \
  -FE"$OUTDIR" \
  -o"$OUTDIR/ref_gl2.dll" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -dRENDERERDLL -dREF_GL \
  -vewn \
  -vm5024 \
  ref_gl2.dpr \
  2>&1
