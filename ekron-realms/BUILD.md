# Building Ekron Realms

This document describes how to build the engine and its renderer plugins. The
actively maintained path is a set of small shell scripts that invoke the Free
Pascal Compiler (FPC) directly, one per target binary - this is what every
build in this project's history has actually been built and tested with.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Building the Renderer Plugins](#building-the-renderer-plugins)
- [Building the Qt6 Launcher (macOS, optional)](#building-the-qt6-launcher-macos-optional)
- [Running](#running)
- [Project Structure](#project-structure)
- [Alternative: Lazarus IDE](#alternative-lazarus-ide)
- [Alternative: CMake (experimental, not recommended)](#alternative-cmake-experimental-not-recommended)
- [Troubleshooting](#troubleshooting)

---

## Prerequisites

- **Free Pascal Compiler (FPC)** - this project builds against an FPC 3.3.1
  snapshot managed via [fpcupdeluxe](https://github.com/LongDirtyAnimAlf/fpcupdeluxe),
  which also provides the aarch64 cross-compilers used to target Linux and
  Windows from macOS.
- **SDL2** - required by every platform's video/input glue and by the
  cross-platform boot-time renderer picker (`launcher.pas`).
- **SDL3** - used by some newer client-side code; install alongside SDL2.
- **Qt6** (optional, macOS only) - if installed, the boot-time renderer
  picker uses a native Qt6 window instead of the SDL2 fallback.
- Each `build_*.sh` script hardcodes the absolute paths it expects for its
  FPC binary, RTL units, and (for the Linux/Windows cross builds) the cross
  toolchain and sysroot. Open the script and adjust those paths for your
  machine before running it the first time.

---

## Quick Start

```bash
git clone https://github.com/ringsce/engine.git
cd engine

# Main engine binary, one script per target platform/arch
./build_mac_aarch64.sh        # macOS (Apple Silicon, native)
./build_linux_aarch64.sh      # Linux aarch64 (cross-compiled from macOS)
./build_win_aarch64.sh        # Windows aarch64 (cross-compiled from macOS)
```

Each script places its output next to the source tree:

| Script | Output |
|---|---|
| `build_mac_aarch64.sh` | `build/realms` |
| `build_linux_aarch64.sh` | `build/linux-aarch64/realms` |
| `build_win_aarch64.sh` | `build/win-aarch64/realms.exe` |

The `baseq2/` game data directory lives alongside the binary in each output
folder.

---

## Building the Renderer Plugins

The engine loads its renderer as a runtime plugin (`ref_*.dylib` / `.so` /
`.dll`, selected via the `vid_ref` cvar or the boot-time picker), so each
renderer is built and shipped separately from the main binary:

```bash
# Software rasterizer (portable Pascal, no x86 asm dependency)
./build_ref_soft_mac_aarch64.sh
./build_ref_soft_linux_aarch64.sh
./build_ref_soft_win_aarch64.sh

# Classic fixed-function OpenGL 1.x
./build_ref_gl_mac_aarch64.sh
./build_ref_gl_linux_aarch64.sh
./build_ref_gl_win_aarch64.sh

# OpenGL with GLSL shaders
./build_ref_gl2_mac_aarch64.sh
./build_ref_gl2_linux_aarch64.sh
./build_ref_gl2_win_aarch64.sh

# Metal swapchain presentation - macOS only, no Linux/Windows equivalent
./build_ref_metal_mac_aarch64.sh
```

`ref_gl`/`ref_gl2` also support BC7/BPTC and S3TC (DXT1/3/5) `.dds` texture
replacement for `.bsp` wall textures - no extra build step needed, it's
compiled in.

Build at least one renderer plugin for the platform you're targeting before
running `realms` - without one, the engine falls back to a built-in null
renderer.

---

## Building the Qt6 Launcher (macOS, optional)

```bash
./build_qt6launcher_mac_aarch64.sh
```

Produces `build/libqt6launcher.dylib`. This is entirely optional: if it's
missing, or Qt6 isn't installed, the boot-time picker silently falls back to
its self-contained SDL2 implementation - this only exists on macOS, since
Qt6 (and the `libqt6pas`-style bridge it would need) isn't available for
this project's Linux/Windows aarch64 cross-compile toolchains.

---

## Running

```bash
cd build
./realms                    # shows the renderer picker first
./realms +set vid_ref gl2    # skip the picker, boot straight into a renderer
./realms +set dedicated 1    # dedicated server - picker is skipped automatically
```

(On Windows/Linux output directories, run `realms.exe` / `./realms` from
`build/win-aarch64/` or `build/linux-aarch64/` respectively.)

---

## Project Structure

```
ekron-realms/
├── build_*.sh              # The actual build scripts - one per target binary
├── realms.dpr               # Main program file (actively maintained)
├── realms.lpi                # Lazarus project wrapping realms.dpr
├── launcher.pas              # Boot-time renderer picker (SDL2 + Qt6)
├── engine/client/             # Client: networking, input, sound, console
├── game/server/                # Server: game state, entities, networking
├── game/qcommon/                # Shared: filesystem, cvars, commands, message parsing
├── game/ref_soft/                 # Software rasterizer source
├── game/ref_gl/                    # OpenGL 1.x renderer source
├── game/ref_gl2/                    # OpenGL + GLSL renderer source
├── game/ref_metal/                   # Metal renderer source (macOS)
├── sys/<platform>/                    # Per-platform video/input/sound glue
├── baseq2/                             # Game data (built alongside each binary)
├── Projects/                            # Legacy/parallel project copies - see caveat below
└── CMakeLists.txt, cmake/                # Experimental CMake build - see caveat below
```

---

## Alternative: Lazarus IDE

The root-level `realms.lpi` correctly references `realms.dpr` and is kept in
sync with the shell-script build (both compile the same source files). You
can open `realms.lpi` in Lazarus IDE for editing/debugging convenience, but
the shell scripts remain the actively verified path for actually producing
binaries.

---

## Alternative: CMake (experimental, not recommended)

A `CMakeLists.txt` and `cmake/` module set exist in this repo, but as of this
writing it has two real problems and should not be relied on:

1. **Wrong target architecture.** Configuring on Apple Silicon correctly
   detects ARM64 early in the log, but a later step overrides this and emits
   `-Px86_64` in the final platform flags - i.e. it will try to build an
   Intel binary on an Apple Silicon Mac.
2. **Wrong project files.** It builds via Lazarus/`lazbuild` against
   `Projects/realms.lpi` / `Projects/realms.lpr` - an older, disconnected
   copy of the project, not the root-level `realms.dpr` that the shell
   scripts (and all current engine development) actually use.

It also pulls in two unrelated sub-projects bundled in this repo
(`ide/` "KayteIDE" and `tools/kcc/` "Kayte C Compiler") that have nothing to
do with the Realms engine itself.

If you want to fix it up, start with the architecture-detection logic near
the end of `CMakeLists.txt` and point the Lazarus project lookup at the
root-level `realms.lpi` instead of `Projects/realms.lpi`. Until then, use the
shell scripts above.

---

## Troubleshooting

### "LoadLibrary(...) failed: No such file or directory" when running `realms`

You haven't built a renderer plugin yet (or it's not in the same directory
as the `realms` binary). Build at least one of `ref_soft`/`ref_gl`/`ref_gl2`
for your platform - see [Building the Renderer Plugins](#building-the-renderer-plugins).

### A `build_*.sh` script fails immediately with a path-related error

These scripts hardcode absolute paths to this project's FPC installation,
cross-compiler toolchains, and library locations. Open the script and update
the variables at the top (`FPC`, `UNITS`, `SYSROOT`, etc.) to match your
machine.

### Wrong architecture / Rosetta warnings on Apple Silicon

Make sure you're using `build_mac_aarch64.sh` (not the CMake path - see the
caveat above), and that the FPC binary it points at is the
`aarch64-darwin` build, not an x86_64 one.
