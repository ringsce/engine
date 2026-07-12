#!/bin/bash
# Cross-compile ref_gl2 (OpenGL 2.1 + GLSL renderer) for Linux aarch64
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
UNITS=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux
FD=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build/linux-aarch64
UNITDIR=/Users/pedro/Projects/engine/ekron-realms/build/linux-aarch64/refgl2-units
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

TOOLCHAIN=/opt/homebrew/Cellar/aarch64-unknown-linux-gnu/15.2.0/toolchain
SYSROOT=$TOOLCHAIN/aarch64-unknown-linux-gnu/sysroot
GCCLIB=$TOOLCHAIN/lib/gcc/aarch64-unknown-linux-gnu/15.2.0
CROSS_PREFIX=$TOOLCHAIN/bin/aarch64-linux-gnu-
CROSS_LIB=/Users/pedro/fpcupdeluxe/cross/lib/aarch64-linux

cd "$PROJDIR"
mkdir -p "$UNITDIR"

"$FPC" \
  -Tlinux \
  -Mdelphi \
  -Fu"$UNITS" \
  -Fu"$UNITS/x11" \
  -Fu"$UNITS/fcl-base" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu/Users/pedro/fpcupdeluxe/fpcsrc/packages/opengl/src \
  -Fu"game/Jedi" \
  -Fu"game/qcommon" \
  -Fu"game" \
  -Fu"engine/client" \
  -Fu"engine/kayte" \
  -Fu"game/server" \
  -Fu"game/vulkan" \
  -Fu"sys/linux" \
  -Fu"game/ref_gl2" \
  -Fu"." \
  -Fi"game/Jedi" \
  -Fi"game/qcommon" \
  -Fi"game" \
  -Fi"engine/client" \
  -Fi"game/server" \
  -Fi"game/ref_gl2" \
  -FD"$FD" \
  -XP"$CROSS_PREFIX" \
  -Fl"$SYSROOT/usr/lib" \
  -Fl"$SYSROOT/lib" \
  -Fl"$GCCLIB" \
  -Fl"$CROSS_LIB" \
  -XR"$SYSROOT" \
  -k--sysroot="$SYSROOT" \
  -k-lc \
  -k--allow-shlib-undefined \
  -FU"$UNITDIR" \
  -FE"$OUTDIR" \
  -o"$OUTDIR/ref_gl2.so" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL -dRENDERERDLL -dREF_GL \
  -vewn \
  -vm5024 \
  ref_gl2.dpr \
  2>&1
