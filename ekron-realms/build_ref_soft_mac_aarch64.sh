#!/bin/bash
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
DARWINBASE=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build
UNITDIR=/Users/pedro/Projects/engine/ekron-realms/build/refsoft-units
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"
mkdir -p "$UNITDIR"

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
  -Fu"engine/kayte" -Fu"game/server" -Fu"game/vulkan" -Fu"sys/mac" -Fu"game/ref_soft" -Fu"." \
  -Fi"game/Jedi" -Fi"game/qcommon" -Fi"game" -Fi"engine/client" -Fi"game/server" -Fi"game/ref_soft" \
  -Fl/opt/homebrew/lib \
  -FU"$UNITDIR" -FE"$OUTDIR" -o"$OUTDIR/ref_soft.dylib" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -dRENDERERDLL -dREF_SOFT -vewn -vm5024 \
  ref_soft.dpr 2>&1

rm -f "$OUTDIR/libref_soft.dylib"
