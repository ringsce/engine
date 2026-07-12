#!/bin/bash
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
DARWINBASE=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build
UNITDIR=/Users/pedro/Projects/engine/ekron-realms/build/qbsp-units
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"
mkdir -p "$UNITDIR"

# Plain console tool, not a renderer DLL: no Cocoa/SDL unit paths, no
# Homebrew lib search path, no dylib output naming - just qfiles.pas/
# q_shared.pas (game/qcommon, game) plus the new tools/qbsp units.
"$FPC" -Mdelphi \
  -Fu"$DARWINBASE/rtl" \
  -Fu"$DARWINBASE/fcl-base" \
  -Fu"$DARWINBASE/univint" \
  -Fu"$DARWINBASE/rtl-objpas" \
  -Fu"$DARWINBASE/rtl-extra" \
  -Fu"game/qcommon" -Fu"game" -Fu"tools/qbsp" -Fu"." \
  -Fi"game/qcommon" -Fi"game" -Fi"tools/qbsp" \
  -FU"$UNITDIR" -FE"$OUTDIR" -o"$OUTDIR/qbsp" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -dQBSP -vewn -vm5024 \
  qbsp.dpr 2>&1
