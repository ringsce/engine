# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository overview

This repo actually contains **two independent applications** that happen to share a `projects/` directory and some Pascal units — treat them as separate products:

1. **Desktop LCL apps** (`projects/ccg.lpr`) — Blackjack and Solitaire, built with Lazarus/LCL widgetsets (Cocoa on macOS). Entry point creates `TfrmBlackjack`.
2. **The mobile SDL2 card game** (`projects/ccg_sdl.lpr`) — "Ekron CCG", a hero/weapon/effect/ally/villain card game rendered with SDL2, targeting macOS/Windows/Linux desktop **and** iOS/Android. This is where almost all active development happens.

There's also `web/` (a separate PHP 8.2 + MySQL backend with its own JWT/2FA auth and schema — **not** the schema or auth path the Pascal client actually uses, see Architecture below) and `launch/` (an unrelated Qt/C++ installer/launcher tool).

Expect two FPC installations side by side on a dev machine: the system one (Homebrew, `/usr/local/bin/fpc`, currently 3.2.4) works fine for desktop builds, but iOS/Android/Simulator targets need the fpcupdeluxe toolchain at `~/fpcupdeluxe/fpc/bin/aarch64-darwin/fpc` (3.3.1) — that's the one with `-Tios`/`-Tiphonesim`/`-Tandroid` support and the prebuilt unit sets the build scripts point `-Fu` at.

## Build & run

There is **no automated test suite** in this repo (only tests inside the vendored `tools/SDL2-for-Pascal/tests` and `tools/SDL3-for-Pascal/tests` libraries, which aren't ours). Verifying a change means actually compiling and running the relevant target.

### Desktop (macOS / Windows / Linux)

```bash
# Interactive multi-target build: macOS native, Windows x86_64/ARM64,
# Linux ARM64, SDL2 or SDL3 variants (menu options 1-8)
./build_windows_macos.sh

# Blackjack/Solitaire LCL app only (macOS Cocoa widgetset)
./build.sh
open projects/Blackjack.app
```

For the SDL2 mobile game specifically, compile `projects/ccg_sdl.lpr` directly with `fpc` (see `build_windows_macos.sh` for the exact flags per target) or `/Applications/lazarus/lazbuild --build-all projects/ccg_sdl.lpr`. `ccg_sdl_standalone.lpr` / `ccg_sdl3_standalone.lpr` are trimmed variants that skip the MySQL-backed login phase entirely (no `unit_db`/`unit_screens`/`sqldb`/`mysql80conn`) — use these for targets with no MySQL client library available for cross-linking (e.g. `aarch64-linux`, `aarch64-win64`).

The SDL2 mobile game needs a MySQL server reachable via `projects/config.ini` (gitignored; see `[database]` section) or it falls back to running with `db = nil` — the SDL window and login UI still come up, but login/register/platform-auth show "running offline" instead of crashing. Set up the database with `mysql -u root -p < projects/schema.sql` (creates the `ccg_game` database and tables; see the file header for creating a scoped `ccg_app` user, and its migration block at the bottom if a `ccg_game` database already exists from before the platform-login/card-catalog columns were added).

### iOS

```bash
./build_ios_macos.sh       # device build - needs a real CODE_SIGN_IDENTITY
```

Device builds still go through that script. **Simulator builds go through Xcode, not a shell script**: open `ios/Ekron CCG/Ekron CCG.xcodeproj`, pick a Simulator destination, and Cmd+R. The "Ekron CCG" target is a placeholder SwiftUI shell (`Ekron_CCGApp.swift`/`ContentView.swift`) — the actual game never runs as Swift code. Its last build phase, a Run Script phase pointing at `ios/Ekron CCG/BuildFPCSimulator.sh`, cross-compiles `ccg_sdl.lpr` with FPC for `-Tiphonesim` after Xcode's own Sources/Frameworks/Resources phases run, then overwrites the Mach-O Xcode just linked (same path/filename, so the auto-generated Info.plist's `CFBundleExecutable` still matches) and copies `assets/`/`assets.pk4` into the bundle. Xcode code-signs automatically afterward, so the script never touches `codesign` itself. `ENABLE_USER_SCRIPT_SANDBOXING` is off on that target so the script can reach the FPC toolchain outside the project directory (`~/fpcupdeluxe`).

Both the device script and the Simulator Xcode phase compile the full app (MySQL client, card catalog downloader, Game Center bridge) and link against SDL2/SDL2_image/SDL2_ttf static libraries built from upstream source specifically for iOS, vendored in `ios-libs/aarch64` (device) and `ios-libs/aarch64-sim` (Simulator) — there is no system SDL2 for iOS, these must be prebuilt via CMake (`CMAKE_SYSTEM_NAME=iOS`, `CMAKE_OSX_SYSROOT=iphonesimulator` for the Simulator variant) before either can link.

A few things worth knowing before touching these builds:
- FPC's `-Tios` and `-Tiphonesim` are real, separate OS targets from `-Tdarwin`, even though all three are technically "arm64 Apple." Using `-Tdarwin` instead tags the object code as macOS, and it won't link against iOS-tagged frameworks.
- `ccg_sdl.lpr` calls `SDL_UIKitRunApp` directly from its own program entry block on iOS/Simulator instead of going through a separate C `main()`. SDL2 needs the `UIApplicationMain` bootstrap, but a hand-written `main()` shim ends up fighting FPC's own generated entry point for the `_main` symbol.
- The vendored `tools/SDL2-for-Pascal` binding's iOS/UIKit support was incomplete upstream (an unconditional `uses CocoaAll`, wrong `SDL_VIDEO_DRIVER_*` selection, missing `GLuint`/`UIWindow` types). That's patched directly in `tools/SDL2-for-Pascal/units/sdl2.pas` and `sdlsyswm.inc`, so don't assume those vendored files are untouched upstream code.

### Android

```bash
./build_android.sh
```

**Currently blocked**: this repo's FPC toolchain has no prebuilt RTL for `-Tandroid`, and bootstrapping an Android cross-compiler from source fails on an NDK/linker incompatibility (see comments in `build_android.sh`). The `android/` Gradle project (`MainActivity.kt` extends SDL's `SDLActivity`, wraps Play Games sign-in, bridges to the native lib via JNI) and `projects/platformauth_android.inc` are both written, but neither has actually compiled yet — treat them as less trustworthy than the iOS side until that toolchain gap is fixed. Real sign-in also needs the official SDL2 Android Java sources vendored in (`org/libsdl/app/*.java`, not included — see `android/README.md`) and a Play Games Services app ID.

`ccg_sdl.lpr` builds as a `library` exporting `SDL_main` on Android (matching what SDL's `SDLActivity` Java glue expects to `dlsym`), unlike every other platform where it's a plain `program`.

## Architecture

### Mobile game engine layering

`ccg_sdl.lpr` (main loop, SDL window/renderer, auth-phase state machine) →
`EkronMobileUI` (touch/gesture handling, mobile HUD) →
`EkronGame` (`TEkronCard`/`TEkronCardType` = hero/weapon/effect/ally/villain, `TEkronGameEngine`, combat) →
`EkronCombat` / `EkronDice` (2D6/3D6 mechanics — block/critical rolls, mana bonuses).

Don't confuse `TEkronCard` (`EkronGame.pas`, the real mobile card model) with `TCard`/`CardEngine.pas` (a Suit/Rank playing-card model) — the latter only belongs to the separate desktop Blackjack/Solitaire LCL apps, and isn't relevant to mobile work.

### Auth: two paths, only one is live

- **`unit_db.pas`'s `TGameDB`** does direct MySQL (`sqldb`/`mysql80conn`) and is what `ccg_sdl.lpr` actually uses — `TApp.DoLogin`/`DoRegister` in `unit_screens.pas` call straight into it. Schema is `projects/schema.sql`.
- **`loginmanager.pas`** (HTTP-based, `TFPHTTPClient`/JSON) is never instantiated anywhere — dead scaffolding, not part of the real flow. Don't extend it expecting it to be reachable from the game.
- **`apiconfig.pas`** centralizes the backend base URL/endpoints and *is* live — both `cardcatalog.pas` (card manifest fetch) and the platform-auth flow route through it.
- **Platform sign-in** (`platformauth.pas` + `platformauth_ios.inc`/`platformauth_android.inc`) authenticates via Game Center/Play Games and calls `TGameDB.LoginOrRegisterByPlatformId`, which creates an account on first sign-in using the same `users` table (nullable `email`/`password_hash` for platform-only accounts, unique `platform_provider`+`platform_id`). The iOS side uses a small Objective-C shim (`platformauth_ios_shim.m`) since `GKLocalPlayer.authenticateHandler` takes a block, and FPC's Objective-C block support isn't reliable enough to use directly.

### Card catalog download system

`cardcatalog.pas` fetches a JSON card manifest (contract documented at the top of `apiconfig.pas`) on a background `TThread`, caches art in `assets/cards_cache/`, and falls back to a built-in default card set if the network/backend is unavailable — the game must always launch regardless of connectivity. `EkronMobileUI.InitializeGame` builds hands from the catalog instead of hardcoded cards; `EkronGame.CreateEkronCardFaceTexture` tries the cached PNG via `IMG_LoadTexture` before falling back to procedural rendering.

### Database

`projects/schema.sql` is the canonical schema for `unit_db.pas` (database `ccg_game`) — apply it fresh, or use the commented migration block at the bottom of the file for an already-deployed database. **`web/database/schema.sql` is a separate, unrelated schema** (database `ekron_game`) belonging to the standalone PHP backend in `web/` — it doesn't back anything the Pascal client queries.

### Cross-target patterns worth knowing before changing `ccg_sdl.lpr`

The `program`/`library` declaration and the top-level `uses` clause are conditionally compiled per platform (`{$IFDEF ANDROID}`, `{$IFDEF IOS}`, `{$IFDEF IPHONESIM}`) — check all three branches when changing entry-point behavior, not just the desktop path. Game logic itself lives in `RunGame`, called identically from every platform's entry block.

### Vendored dependencies

`tools/SDL2-for-Pascal` and `tools/SDL3-for-Pascal` are vendored Pascal bindings, not pristine upstream — the SDL2 one has local iOS-support patches (see above). Check for local modifications before assuming an upstream update is a clean drop-in.
