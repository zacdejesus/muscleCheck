package com.zadkiel.musclecheck.data.coach

import com.google.firebase.appcheck.AppCheckProviderFactory
import com.google.firebase.appcheck.debug.DebugAppCheckProviderFactory

/**
 * Debug builds: no Play Store and no release signature, so Play Integrity would always
 * fail. The debug provider logs a token to Logcat ("Enter this debug secret into the allow
 * list…"); register it under App Check → Apps → Manage debug tokens in the Firebase
 * console. The library is a debugImplementation, so it never ships in a release build.
 */
internal object AppCheckProviders {
    fun factory(): AppCheckProviderFactory = DebugAppCheckProviderFactory.getInstance()
}
