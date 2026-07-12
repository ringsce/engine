#!/bin/bash
# Cross-compile realms for Windows aarch64
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
UNITS=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-win64/rtl
FD=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin
MINGW=/Users/pedro/fpcupdeluxe/cross/llvm-mingw/bin
MINGWLIB=/Users/pedro/fpcupdeluxe/cross/llvm-mingw/aarch64-w64-mingw32/lib
CROSS_LIB=/Users/pedro/fpcupdeluxe/cross/lib/aarch64-win64
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build/win-aarch64
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"

"$FPC" \
  -Twin64 \
  -Mdelphi \
  -Fu"$UNITS" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu"game/Jedi" \
  -Fu"game/qcommon" \
  -Fu"game" \
  -Fu"engine/client" \
  -Fu"engine/kayte" \
  -Fu"game/server" \
  -Fu"game/vulkan" \
  -Fu"sys/win" \
  -Fu"." \
  -Fi"game/Jedi" \
  -Fi"game/qcommon" \
  -Fi"game" \
  -Fi"engine/client" \
  -Fi"game/server" \
  -FD"$FD" \
  -XP"aarch64-w64-mingw32-" \
  -FD"$MINGW" \
  -Fl"$MINGWLIB" \
  -Fl"$CROSS_LIB" \
  -k-lmsvcrt \
  -k-lucrt \
  -FU"$OUTDIR" \
  -FE"$OUTDIR" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL \
  -vewn \
  -vm5024 \
  realms.dpr \
  2>&1

mkdir -p "$OUTDIR/baseq2"
cp -n assets/baseq2/*.cfg "$OUTDIR/baseq2/" 2>/dev/null || true
cp -n "$CROSS_LIB/SDL2.dll" "$OUTDIR/" 2>/dev/null || true
