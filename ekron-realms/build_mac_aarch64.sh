#!/bin/bash
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
DARWINBASE=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"

"$FPC" -Mdelphi \
  -Fu"$DARWINBASE/rtl" \
  -Fu"$DARWINBASE/fcl-base" \
  -Fu"$DARWINBASE/cocoaint" \
  -Fu"$DARWINBASE/univint" \
  -Fu"$DARWINBASE/rtl-objpas" \
  -Fu"$DARWINBASE/rtl-extra" \
  -Fu"$DARWINBASE/fcl-process" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu"game/Jedi" -Fu"game/qcommon" -Fu"game" -Fu"engine/client" \
  -Fu"engine/kayte" -Fu"game/server" -Fu"game/vulkan" -Fu"sys/mac" -Fu"." \
  -Fi"game/Jedi" -Fi"game/qcommon" -Fi"game" -Fi"engine/client" -Fi"game/server" \
  -Fl/opt/homebrew/lib \
  -FU"$OUTDIR" -FE"$OUTDIR" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -vewn -vm5024 \
  realms.dpr 2>&1

mkdir -p "$OUTDIR/baseq2"
cp -n assets/baseq2/*.cfg "$OUTDIR/baseq2/" 2>/dev/null || true
