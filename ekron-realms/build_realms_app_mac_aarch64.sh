#!/bin/bash
set -e

PROJDIR=/Users/pedro/Projects/engine/ekron-realms
OUTDIR="$PROJDIR/build"
APP="$OUTDIR/Realms.app"
CONTENTS="$APP/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"
FW_DIR="$CONTENTS/Frameworks"

cd "$PROJDIR"

# --- 1. Compile the engine binary (and make sure it's fresh) ---
echo "--- Building realms (aarch64) ---"
"$PROJDIR/build_mac_aarch64.sh"

# --- 2. Assemble the .app bundle skeleton ---
# Standard Apple bundle layout (executables in MacOS/, dylibs in Frameworks/,
# data in Resources/) - codesign's --deep --strict verification gets upset
# about plain data files sitting directly in Contents/MacOS, treating that
# directory as executable-only by convention.
echo "--- Assembling ${APP} ---"
rm -rf "$APP"
mkdir -p "$MACOS_DIR" "$RES_DIR" "$FW_DIR"

cp "$PROJDIR/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$PROJDIR/Resources/realms.icns" "$RES_DIR/realms.icns"

cp "$OUTDIR/realms" "$MACOS_DIR/realms_bin"
for lib in ref_soft.dylib ref_gl.dylib ref_gl2.dylib ref_metal.dylib; do
    [ -f "$OUTDIR/$lib" ] && cp "$OUTDIR/$lib" "$FW_DIR/$lib"
done
mkdir -p "$RES_DIR/baseq2"
cp -R "$PROJDIR/assets/baseq2/." "$RES_DIR/baseq2/"

# pics/colormap.pcx (plus conchars.pcx etc.) isn't in assets/baseq2 - every
# renderer fatal-errors at startup without it. Prefer a tracked copy under
# assets/ if one ever gets added there; otherwise fall back to whatever's
# sitting in the local (gitignored) build/baseq2/pics, which is where these
# happen to live on this machine today. Their provenance (original Quake2
# data vs. something else) isn't known, so they're deliberately not copied
# into assets/ here - only into the gitignored bundle output.
if [ -d "$PROJDIR/assets/baseq2/pics" ]; then
    cp -R "$PROJDIR/assets/baseq2/pics" "$RES_DIR/baseq2/pics"
elif [ -d "$OUTDIR/baseq2/pics" ]; then
    echo "Note: using pics/ from local build/baseq2 (not tracked in git, provenance unknown)."
    cp -R "$OUTDIR/baseq2/pics" "$RES_DIR/baseq2/pics"
else
    echo "Warning: no pics/colormap.pcx found anywhere - the bundled app will" \
         "fatal-error on launch. Put a colormap.pcx (and ideally conchars.pcx," \
         "16to8.dat, fog.pcx, warp.pcx, intensity.pcx) in assets/baseq2/pics/" \
         "or build/baseq2/pics/ and re-run this script."
fi

# The compiled engine looks up its data/renderer libs with bare relative
# names (fs_basedir defaults to '.', LoadLibrary("ref_soft.dylib") has no
# path) - this wrapper is the real CFBundleExecutable: it cd's into
# Contents/Resources (so "./baseq2" resolves) and adds Contents/Frameworks
# to DYLD_LIBRARY_PATH (so the bare-name dlopen() of the ref_*.dylib
# renderers finds them) before exec'ing the actual engine binary.
cat > "$MACOS_DIR/Realms" <<'EOF'
#!/bin/bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR/../Resources"
export DYLD_LIBRARY_PATH="$DIR/../Frameworks:$DYLD_LIBRARY_PATH"
exec "$DIR/realms_bin" "$@"
EOF
chmod +x "$MACOS_DIR/Realms"

# --- 3. Embed SDL2 and relink against the bundled copy ---
# realms_bin and the ref_*.dylib renderers all link Homebrew's SDL2 by its
# absolute /opt/homebrew path, which only exists on a machine with Homebrew
# installed. Copy the dylib into the bundle and repoint every consumer at
# @loader_path so the bundle is self-contained on a machine without Homebrew.
# (The real floor this buys is macOS 15.0 - Homebrew's own SDL2 build
# minimum - not 11.0; getting to a true 11.0 floor would need an SDL2 build
# from source with -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0, not done here.)
SDL2_ABS="/opt/homebrew/opt/sdl2/lib/libSDL2-2.0.0.dylib"
cp "$SDL2_ABS" "$FW_DIR/libSDL2-2.0.0.dylib"
chmod 755 "$FW_DIR/libSDL2-2.0.0.dylib"
install_name_tool -id "@loader_path/libSDL2-2.0.0.dylib" "$FW_DIR/libSDL2-2.0.0.dylib"

# realms_bin lives in Contents/MacOS - one level above Contents/Frameworks.
install_name_tool -change "$SDL2_ABS" "@loader_path/../Frameworks/libSDL2-2.0.0.dylib" "$MACOS_DIR/realms_bin"

# The ref_*.dylib renderers live in Contents/Frameworks - sibling of libSDL2.
for lib in ref_soft.dylib ref_gl.dylib ref_gl2.dylib ref_metal.dylib; do
    [ -f "$FW_DIR/$lib" ] || continue
    install_name_tool -change "$SDL2_ABS" "@loader_path/libSDL2-2.0.0.dylib" "$FW_DIR/$lib"
done

# --- 4. Ad-hoc code sign (required for arm64 binaries to launch at all) ---
echo "--- Ad-hoc signing ${APP} ---"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP" && echo "Signature verified (ad-hoc)."

echo "--- Done: ${APP} ---"
