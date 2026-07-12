#!/bin/bash
# Build the example C/C++/Objective-C native bridge dylibs - see
# bridges.md. These are minimal, self-contained templates demonstrating
# the pattern (compile with the system's real clang/clang++/Objective-C
# compiler, expose a flat extern "C" ABI, load dynamically from Pascal via
# game/qcommon/nativebridge.pas) - not engine features themselves. Copy
# whichever one matches what you're wrapping and go from there.
set -e

PROJDIR=/Users/pedro/Projects/engine/ekron-realms
OUTDIR="$PROJDIR/build"
SRCDIR="$PROJDIR/sys/mac/bridges"

mkdir -p "$OUTDIR"
cd "$PROJDIR"

clang -std=c11 -dynamiclib \
  -o "$OUTDIR/libcbridge_example.dylib" \
  "$SRCDIR/c_example.c"

clang++ -std=c++17 -dynamiclib \
  -o "$OUTDIR/libcppbridge_example.dylib" \
  "$SRCDIR/cpp_example.cpp"

clang -x objective-c -std=c11 -dynamiclib -framework Foundation \
  -o "$OUTDIR/libobjcbridge_example.dylib" \
  "$SRCDIR/objc_example.m"

echo "Built:"
echo "  $OUTDIR/libcbridge_example.dylib"
echo "  $OUTDIR/libcppbridge_example.dylib"
echo "  $OUTDIR/libobjcbridge_example.dylib"
