#!/bin/bash
# Build kcc (the Kayte C Compiler, tools/kcc) for use as part of this
# engine's native-bridge toolchain - see bridges.md for what that means and
# how it's used. This only builds the kcc compiler driver itself; the
# Saturn/Dreamcast SH-2/SH-4 cross-toolchain targets that tools/kcc also
# supports are unrelated to this engine and are explicitly disabled below
# (they'd otherwise try to build a full GCC cross-compiler from source).
set -e

PROJDIR=/Users/pedro/Projects/engine/ekron-realms
KCCDIR="$PROJDIR/tools/kcc"
BUILDDIR="$KCCDIR/build"

mkdir -p "$BUILDDIR"
cd "$BUILDDIR"

cmake .. \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SATURN_TOOLS=OFF \
  -DBUILD_GCC_SH2=OFF \
  -DINSTALL_GCC_SH2=OFF

cmake --build . -j"$(sysctl -n hw.ncpu)" --target kcc

echo ""
echo "kcc built: $BUILDDIR/bin/kcc"
"$BUILDDIR/bin/kcc" --version
