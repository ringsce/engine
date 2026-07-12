# Native bridges: calling C / C++ / Objective-C libraries from the engine

This documents the pattern used to wrap native C, C++, or Objective-C
libraries so Pascal code (the engine, or any tool in this repo) can call
into them. It's the same mechanism the Qt6 boot-time renderer picker
(`sys/mac/qt6launcher.cpp`) already uses in production - this just
generalizes and documents it, with three minimal example bridges to copy
from.

## The pattern

1. Write the native side as a small `.c`/`.cpp`/`.m` file exposing a flat
   `extern "C"` (or plain C, which is already flat) ABI - no C++ name
   mangling, no Objective-C message-send calling convention leaking
   through the boundary. Wrap whatever real classes/APIs you need
   internally; only the boundary functions need to be flat.
2. Compile it into a `.dylib` (macOS) - see
   `build_bridge_examples_mac_aarch64.sh` for the three example invocations
   (`clang`, `clang++`, `clang -x objective-c`, each just `-dynamiclib`).
3. Load it from Pascal at runtime via `game/qcommon/nativebridge.pas`
   (`NativeBridge_LoadProc` / `NativeBridge_GetProc` / `NativeBridge_Unload`),
   exactly like `sys/mac/vid_macos.pas` loads the `ref_*.dylib` renderer
   plugins. This is a *runtime* load (`dynlibs.LoadLibrary`), not a
   link-time dependency - if the dylib is missing, the calling Pascal code
   gets back a nil proc pointer and decides what to do (fall back, skip a
   feature, or fail loudly - that's a per-caller decision, same as
   `launcher.pas` falling back from the Qt6 picker to the SDL2 one).

## Examples

`sys/mac/bridges/` has one minimal, self-contained template per language,
each demonstrating something a real wrapper would actually need to handle:

- **`c_example.c`** - plain functions, a pointer/array parameter
  (`c_bridge_dot3`). No memory-ownership concerns since nothing is
  allocated across the boundary.
- **`cpp_example.cpp`** - a real C++ class (`Greeter`, using `std::string`)
  wrapped behind flat functions. Demonstrates the ownership-transfer
  pattern: `cpp_bridge_greet()` returns a heap-allocated string the caller
  must release via the matching `cpp_bridge_free_string()` - never assume
  Pascal's `FreeMem`/`Dispose` can free memory a C++ `malloc`/`new`
  allocated, always provide a matching free function from the same side
  that allocated it.
- **`objc_example.m`** - calls a real Foundation API (`NSProcessInfo`) and
  returns the result through the same flat-ABI/matching-free-function
  pattern as the C++ example.

Build all three with `build_bridge_examples_mac_aarch64.sh`, then run
`test_bridges.dpr` to see all three loaded and called from Pascal:

```bash
./build_bridge_examples_mac_aarch64.sh
# compile test_bridges.dpr with the same FPC toolchain the rest of the
# project uses (see build_mac_aarch64.sh for the exact -Fu paths), then:
cd build && ./test_bridges
```

Expected output (verified on this machine):

```
=== C bridge (libcbridge_example.dylib) ===
  c_bridge_add(3, 4) = 7
  c_bridge_dot3((1,2,3), (4,5,6)) = 32.00
=== C++ bridge (libcppbridge_example.dylib) ===
  Hello, Pedro (from C++)
=== Objective-C bridge (libobjcbridge_example.dylib) ===
  macOS version: Version 26.5.1 (Build 25F80)
```

## What compiles the native side: clang, not tools/kcc

`tools/kcc` (the Kayte C Compiler, built via `build_kcc_mac_aarch64.sh`) is
a separate, early-stage educational C/Objective-C compiler project bundled
in this repo. It was evaluated for this exact purpose and **rejected for
now** after concrete testing turned up a real codegen bug: a source file
with no `main()` (i.e. a pure library - exactly what a bridge is) either
emits a function body that's just `mov w0, #0` regardless of what the
function actually computes, or drops a function from the output entirely
once more than one is present. This isn't a missing-feature gap, it's
silently wrong machine code, so it isn't safe to build real bridges with
yet.

`build_kcc_mac_aarch64.sh` still builds the `kcc` binary itself (it does
correctly compile small *self-contained programs with a `main()`*, just
not multi-function library code) - that script is kept because it's real,
working build infrastructure for whatever `tools/kcc` becomes later. The
bridges above, and any new ones, should use the system's real
`clang`/`clang++`/Objective-C compiler instead, as shown.

## Adding a new bridge

1. Copy whichever example under `sys/mac/bridges/` matches your language.
2. Add a build invocation for it (either append to
   `build_bridge_examples_mac_aarch64.sh` if it's another example/template,
   or give a real feature its own `build_<name>_mac_aarch64.sh`, the way
   `build_qt6launcher_mac_aarch64.sh` does for the Qt6 picker).
3. From Pascal, `uses nativebridge;` and call `NativeBridge_LoadProc`.
4. Decide what happens if the dylib isn't there - that's intentionally not
   handled inside `nativebridge.pas` itself (see the comment at the top of
   that unit for why).

This is currently a macOS-only pattern (`.dylib`, Homebrew/system
toolchain). The same approach extends to `.so`/Linux and `.dll`/Windows in
principle - `nativebridge.pas` itself has no macOS-specific code - but
that hasn't been built or tested for those platforms yet.
