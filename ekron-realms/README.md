# Ekron Realms

## Overview

**Ekron Realms** is an open-source first-person shooter engine - a Free Pascal / FreePascal port of the id Tech 2 (Quake II) engine lineage, with a renderer-plugin architecture, native launchers, and ongoing ports to additional platforms. Whether you're diving into the engine internals or contributing a renderer feature, Ekron Realms is built for community-driven development.

## Key Features

  * **Open Source**: Licensed under the **GNU Affero General Public License v3 (AGPLv3)** - see [LICENSE](LICENSE).
  * **Pluggable Renderer Architecture**: The engine loads its renderer as a runtime plugin (`ref_*.dylib` / `.so` / `.dll`), selected via the `vid_ref` cvar:
      * `ref_soft` - the original software rasterizer, ported to be portable Pascal (no x86 assembly dependency).
      * `ref_gl` - classic fixed-function OpenGL 1.x.
      * `ref_gl2` - OpenGL with GLSL shaders.
      * `ref_metal` - Metal swapchain presentation (macOS only).
  * **Boot-first renderer picker**: a small launcher window lets you choose a renderer before the engine boots, writing the choice into `baseq2/config.cfg`. On macOS it's a native Qt6 window (`libqt6launcher.dylib`); everywhere else (and as a macOS fallback if Qt6 isn't installed) it's a self-contained SDL2 picker with no external asset dependencies.
  * **Cross-platform build scripts**: Linux, Windows, and macOS are built via FPC's cross-compilers directly (see [Building](#building) below) - no Lazarus IDE required for day-to-day builds.
  * **In-progress platform ports**: early-stage Android (`sys/android`, Gradle project skeleton) and iOS (`sys/ios`) scaffolding exists in the tree; these are not yet at feature parity with desktop.
  * **Texture pipeline extras**: the OpenGL renderers (`ref_gl`/`ref_gl2`) support `.dds` texture replacement for `.bsp` wall textures - BC7/BPTC and classic S3TC (DXT1/3/5, aka BC1-3) - as a transparent high-res override alongside the original `.wal` textures.

## Getting Started

### Prerequisites

  * **Free Pascal Compiler (FPC)** 3.2+ (this project builds and tests against an FPC 3.3.1 snapshot via [fpcupdeluxe](https://github.com/LongDirtyAnimAlf/fpcupdeluxe)).
  * **SDL2** (required by every platform's video/launcher code) and, optionally, **SDL3**.
  * **Qt6** (optional, macOS only) - if installed, the boot launcher uses a native Qt6 window instead of the SDL2 fallback.
  * Platform cross-compile toolchains as needed (see each `build_*.sh` script's header for the exact paths it expects).

### Building

The project builds via a set of small, single-purpose shell scripts that invoke FPC directly - one per target platform/architecture, plus one per renderer plugin:

```bash
git clone https://github.com/ringsce/engine.git
cd engine

# Main engine binary
./build_mac_aarch64.sh        # macOS (Apple Silicon)
./build_linux_aarch64.sh      # Linux (aarch64, cross-compiled from macOS)
./build_win_aarch64.sh        # Windows (aarch64, cross-compiled from macOS)

# Renderer plugins (build the ones you want to use)
./build_ref_soft_mac_aarch64.sh
./build_ref_gl_mac_aarch64.sh
./build_ref_gl2_mac_aarch64.sh
./build_ref_metal_mac_aarch64.sh   # macOS only
# ...and the matching _linux_aarch64.sh / _win_aarch64.sh variants

# Optional: native Qt6 launcher window (macOS only, requires Qt6 installed)
./build_qt6launcher_mac_aarch64.sh
```

Build output lands in `build/` (and `build/linux-aarch64/`, `build/win-aarch64/` for the cross-compiled targets), alongside the `baseq2/` game data directory. Run it from there:

```bash
cd build
./realms                       # shows the renderer picker first
./realms +set vid_ref gl2       # skip the picker, boot straight into a renderer
```

A Lazarus project file (`realms.lpi`) is also present for those who prefer building/debugging through the Lazarus IDE, though the shell scripts above are the actively maintained path.

### Platform-Specific Notes

  * **Linux / macOS / Windows**: each platform's `sys/<platform>/` directory holds the SDL2-backed video/input/sound glue; SDL2 must be discoverable by the linker (see the relevant `build_*.sh` for the exact `-Fl`/`-Fu` paths used).
  * **macOS**: renderer plugins and the Qt6 launcher link against Homebrew-installed SDL2/SDL3/Qt6.
  * **Android/iOS**: scaffolding only at this point (`sys/android`, `sys/ios`) - not yet a supported build target.

## Contributing

We encourage developers of all skill levels to contribute! Whether you're fixing bugs, adding features, or enhancing documentation, your efforts are greatly valued.

### How to Contribute

1.  **Fork the Repository**: Create a fork on GitHub.
2.  **Create a Branch**: Develop your changes on a dedicated branch.
3.  **Submit a Pull Request**: Open a pull request against the `main` branch.

For more details, see [CONTRIBUTING.md](CONTRIBUTING.md).

### Areas to Contribute

  * **Renderer work**: extend `ref_soft`/`ref_gl`/`ref_gl2`/`ref_metal`, or port the renderer plugin model to Linux/Windows for features that currently only exist on macOS (e.g. the Qt6 launcher).
  * **Platform ports**: bring the Android/iOS scaffolding up to parity with the desktop build.
  * **Gameplay Features**: levels, maps, AI behavior.
  * **Bug Fixes**: resolve issues reported by the community.
  * **Documentation**: help make the project easier to understand for newcomers.

## License

Ekron Realms is licensed under the **GNU Affero General Public License v3.0**. See the [LICENSE](LICENSE) file for the full text.

## Community and Support

Join our community to help shape the future of Ekron Realms:

  * **GitHub Issues**: Report bugs, request features, or propose ideas.
  * **Community Discussions**: Share insights and engage with developers and players.
  * **Code Contributions**: Fork the repository and start coding!

### Stay Updated

  * Follow the project on [GitHub](https://github.com/ringsce/engine).
  * Join the development discussions.
  * Stay tuned for new releases and updates.

-----

[Support the project on PayPal](https://paypal.me/gleentech)
