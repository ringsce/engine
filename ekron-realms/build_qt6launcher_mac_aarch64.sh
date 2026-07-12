#!/bin/bash
# Build libqt6launcher.dylib - native Qt6 renderer-picker window used by
# launcher.pas on macOS (loaded dynamically; the SDL2 picker stays as the
# fallback if this dylib is missing or fails to load). macOS only - Qt6
# isn't available for this project's Linux/Windows aarch64 cross-compile
# toolchains.
set -e

QTDIR=/opt/homebrew/opt/qt
OUTDIR=/Users/pedro/Projects/engine/ekron-realms/build
PROJDIR=/Users/pedro/Projects/engine/ekron-realms

cd "$PROJDIR"
mkdir -p "$OUTDIR"

clang++ -std=c++17 -dynamiclib \
  -F"$QTDIR/lib" \
  -I"$QTDIR/lib/QtWidgets.framework/Headers" \
  -I"$QTDIR/lib/QtGui.framework/Headers" \
  -I"$QTDIR/lib/QtCore.framework/Headers" \
  -framework QtWidgets -framework QtGui -framework QtCore \
  -Wl,-rpath,"$QTDIR/lib" \
  -o "$OUTDIR/libqt6launcher.dylib" \
  sys/mac/qt6launcher.cpp
