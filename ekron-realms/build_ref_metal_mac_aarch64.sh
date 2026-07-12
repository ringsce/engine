#!/bin/bash
# Build ref_metal (Metal swapchain presentation, OpenGL2/GLSL for geometry) - macOS only
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
DARWINBASE=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build
UNITDIR=/Users/pedro/Projects/engine/ekron-realms/build/refmetal-units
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
  -Fu"$DARWINBASE/opengl" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu"game/Jedi" -Fu"game/qcommon" -Fu"game" -Fu"engine/client" \
  -Fu"engine/kayte" -Fu"game/server" -Fu"game/vulkan" -Fu"sys/mac" -Fu"game/ref_metal" -Fu"." \
  -Fi"game/Jedi" -Fi"game/qcommon" -Fi"game" -Fi"engine/client" -Fi"game/server" -Fi"game/ref_metal" \
  -Fl/opt/homebrew/lib \
  -FU"$UNITDIR" -FE"$OUTDIR" -o"$OUTDIR/ref_metal.dylib" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -dRENDERERDLL -dREF_GL -vewn -vm5024 \
  ref_metal.dpr 2>&1

rm -f "$OUTDIR/libref_metal.dylib"
