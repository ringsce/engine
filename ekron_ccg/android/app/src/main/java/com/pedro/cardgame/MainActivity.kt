package com.pedro.cardgame

import android.util.Log
import com.google.android.gms.games.PlayGames
import org.libsdl.app.SDLActivity

/**
 * Extends SDL2's own Activity so the FPC-compiled native game (libcardgamesdl.so,
 * see build_android.sh) keeps running exactly as it does today, with Play
 * Games sign-in layered on top.
 *
 * JNI bridge with projects/platformauth_android.inc:
 *  - Pascal -> Kotlin: calls the static requestPlayGamesSignIn() below via a
 *    plain JNI call (SDL_AndroidGetJNIEnv/GetActivity + GetStaticMethodID).
 *  - Kotlin -> Pascal: nativeOnPlayGamesSignInResult, exported from the
 *    native library (see ccg_sdl.lpr's Android `exports` clause).
 *
 * Requires org/libsdl/app/SDLActivity.java (and its siblings: SDL.java,
 * SDLSurface.java, SDLAudioManager.java, SDLControllerManager.java,
 * SDLInputConnection.java, HIDDevice*.java) vendored from the official
 * SDL 2.0.10 release (matching tools/SDL2-for-Pascal's
 * SDL_MAJOR/MINOR/PATCHLEVEL) into this same java/org/libsdl/app/
 * directory before this builds - grab them from
 * https://github.com/libsdl-org/SDL/tree/release-2.0.10/android-project/app/src/main/java/org/libsdl/app
 * rather than retyping them.
 */
class MainActivity : SDLActivity() {

    companion object {
        private const val TAG = "EkronPlayGames"

        @JvmStatic
        external fun nativeOnPlayGamesSignInResult(
            success: Boolean,
            playerId: String?,
            displayName: String?,
            errorMessage: String?
        )

        // Called from Pascal (platformauth_android.inc) via a static JNI
        // method lookup on this class. Must run sign-in on the UI thread;
        // GamesSignInClient callbacks land back on the caller's looper.
        @JvmStatic
        fun requestPlayGamesSignIn() {
            val activity = mSingleton ?: run {
                nativeOnPlayGamesSignInResult(false, null, null, "Activity not available")
                return
            }
            activity.runOnUiThread {
                val signInClient = PlayGames.getGamesSignInClient(activity)
                signInClient.isAuthenticated.addOnCompleteListener { isAuthTask ->
                    val authenticated = isAuthTask.isSuccessful && isAuthTask.result.isAuthenticated
                    if (authenticated) {
                        fetchPlayerAndReport(activity)
                    } else {
                        signInClient.signIn().addOnCompleteListener { signInTask ->
                            if (signInTask.isSuccessful && signInTask.result.isAuthenticated) {
                                fetchPlayerAndReport(activity)
                            } else {
                                Log.w(TAG, "Play Games sign-in failed", signInTask.exception)
                                nativeOnPlayGamesSignInResult(
                                    false, null, null,
                                    signInTask.exception?.message ?: "Sign-in was not completed"
                                )
                            }
                        }
                    }
                }
            }
        }

        private fun fetchPlayerAndReport(activity: SDLActivity) {
            PlayGames.getPlayersClient(activity).currentPlayer
                .addOnCompleteListener { playerTask ->
                    if (playerTask.isSuccessful) {
                        val player = playerTask.result
                        nativeOnPlayGamesSignInResult(
                            true, player.playerId, player.displayName, null
                        )
                    } else {
                        Log.w(TAG, "Failed to fetch current player", playerTask.exception)
                        nativeOnPlayGamesSignInResult(
                            false, null, null,
                            playerTask.exception?.message ?: "Could not fetch player info"
                        )
                    }
                }
        }
    }
}
