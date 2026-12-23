package com.zadkiel.musclecheck.data.coach

import com.google.firebase.appcheck.FirebaseAppCheck

/**
 * Installs the App Check provider before any Firebase AI call. AI Logic enforces App
 * Check, so a request made before this runs would be rejected. The provider depends on the
 * build type (`src/debug` or `src/release`).
 */
object AppCheckSetup {
    fun install() {
        FirebaseAppCheck.getInstance().installAppCheckProviderFactory(AppCheckProviders.factory())
    }
}
