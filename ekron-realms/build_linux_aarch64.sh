#!/bin/bash
# Cross-compile realms for Linux aarch64
set -e

FPC=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin/ppca64
UNITS=/Users/pedro/fpcupdeluxe/fpc/units/aarch64-linux
FD=/Users/pedro/fpcupdeluxe/fpc/bin/aarch64-darwin
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build/linux-aarch64
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

TOOLCHAIN=/opt/homebrew/Cellar/aarch64-unknown-linux-gnu/15.2.0/toolchain
SYSROOT=$TOOLCHAIN/aarch64-unknown-linux-gnu/sysroot
GCCLIB=$TOOLCHAIN/lib/gcc/aarch64-unknown-linux-gnu/15.2.0
CROSS_PREFIX=$TOOLCHAIN/bin/aarch64-linux-gnu-
CROSS_LIB=/Users/pedro/fpcupdeluxe/cross/lib/aarch64-linux

cd "$PROJDIR"

"$FPC" \
  -Tlinux \
  -Mdelphi \
  -Fu"$UNITS" \
  -Fu"$UNITS/x11" \
  -Fu"$UNITS/fcl-base" \
  -Fu/Users/pedro/fpc-units/units \
  -Fu"game/Jedi" \
  -Fu"game/qcommon" \
  -Fu"game" \
  -Fu"engine/client" \
  -Fu"engine/kayte" \
  -Fu"game/server" \
  -Fu"game/vulkan" \
  -Fu"sys/linux" \
  -Fu"." \
  -Fi"game/Jedi" \
  -Fi"game/qcommon" \
  -Fi"game" \
  -Fi"engine/client" \
  -Fi"game/server" \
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
  -FU"$OUTDIR" \
  -FE"$OUTDIR" \
  -dBorland -dVer150 -dDelphi7 -dCompiler6_Up -dPUREPASCAL \
  -vewn \
  -vm5024 \
  realms.dpr \
  2>&1

mkdir -p "$OUTDIR/baseq2"
cp -n assets/baseq2/*.cfg "$OUTDIR/baseq2/" 2>/dev/null || true
