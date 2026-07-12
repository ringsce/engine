# Android build (Gradle)

Replaces the old hand-rolled `aapt`/`zip`/`apksigner` packaging in
`build_android.sh`, which produced an APK with no compiled Java in it (it
declared `org.libsdl.app.SDLActivity` as the launcher but never ran
`javac`/`d8`, so that class didn't exist inside the APK).

`build_android.sh` still does the FPC cross-compile (steps 1-4: Android
SDK/NDK setup, compiling `projects/ccg_sdl.lpr` to `libcardgamesdl.so`),
then copies that `.so` into `app/src/main/jniLibs/arm64-v8a/` and runs
`./gradlew assembleDebug` here.

## Before this builds

1. **Gradle wrapper jar**: `gradle/wrapper/gradle-wrapper.jar` isn't
   checked in (it's a compiled binary `build_android.sh` can't generate).
   Open this directory in Android Studio once (it bootstraps the wrapper
   automatically), or run `gradle wrapper` here if you have Gradle
   installed locally.

2. **SDL2 Java sources**: `app/src/main/java/org/libsdl/app/*.java`
   (`SDLActivity.java`, `SDL.java`, `SDLSurface.java`, `SDLAudioManager.java`,
   `SDLControllerManager.java`, `SDLInputConnection.java`, `HIDDevice*.java`)
   need to be vendored from the official SDL release matching
   `tools/SDL2-for-Pascal`'s `SDL_MAJOR_VERSION`/`MINOR`/`PATCHLEVEL`
   (currently 2.0.10):
   https://github.com/libsdl-org/SDL/tree/release-2.0.10/android-project/app/src/main/java/org/libsdl/app
   Not included here - hand-transcribing ~10 interdependent native-bridge
   files risks subtle bugs in code that needs to be exactly right.

3. **Play Games Services App ID**: create an app in Google Play Console
   (Play Games Services -> Setup -> Configuration), register your signing
   key's SHA-1 fingerprint, and fill the real App ID into
   `app/src/main/res/values/strings.xml`'s `game_services_app_id`. Sign-in
   will build without this but won't actually authenticate.

## Known gap: the native `.so` itself

The FPC compile step in `build_android.sh` is blocked independently of
anything above: there's no prebuilt RTL for `-Tandroid`, and bootstrapping
an Android cross-compiler from source fails with
`ld: unknown file type in '.../libc.so'`. This is a known issue class:
recent Android NDKs (r23+) ship a linker-script stub `libc.so` (not a real
ELF object) that only `ld.lld` understands, not the host macOS `ld`, and
`BINUTILSPREFIX="aarch64-linux-android-"` doesn't match this NDK's actual
(unprefixed, LLVM-only) tool names. Fixing this is a separate, larger task
from the Play Games/Gradle work above - see build_android.sh's comments at
the FPC compile step.

## JNI bridge

- Pascal -> Kotlin: `projects/platformauth_android.inc`'s
  `RequestPlatformAuthentication` calls `MainActivity.requestPlayGamesSignIn()`
  via a plain JNI static-method call.
- Kotlin -> Pascal: `MainActivity.kt` calls
  `nativeOnPlayGamesSignInResult`, exported from the native library (see
  `projects/ccg_sdl.lpr`'s Android `exports` clause and
  `projects/platformauth.pas`'s interface section).

This bridge hasn't been compiler-checked (no `-Tandroid` RTL available, per
the gap above) - it follows the same JNI conventions as the rest of the
codebase, but treat it as unverified until it's actually built. The iOS
equivalent (`platformauth_ios.inc`/`.m`) has been compiled and linked
against real frameworks and can be trusted further.
