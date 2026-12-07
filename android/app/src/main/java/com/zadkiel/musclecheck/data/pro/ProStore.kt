package com.zadkiel.musclecheck.data.pro

import com.zadkiel.musclecheck.BuildConfig

/**
 * Whether the app sells Pro, and through what.
 *
 * Pro is sold through RevenueCat when the build has its public Android API key
 * (`revenueCatAndroidKey` Gradle property, `goog_…`: public by design, like the iOS
 * `appl_…` key). Without one, debug builds fall back to [LocalProAccessManager], which grants
 * Pro locally so the paywall can be exercised, and release builds hide every way into the
 * paywall: selling digital goods outside Play Billing breaks Play's Payments policy.
 */
object ProStore {
    val revenueCatApiKey: String = BuildConfig.REVENUECAT_API_KEY

    /** True when purchases go through RevenueCat and Play Billing. */
    val usesRevenueCat: Boolean = revenueCatApiKey.isNotBlank()

    /** Whether the paywall and its entry points are shown at all. */
    val purchasesEnabled: Boolean = usesRevenueCat || BuildConfig.DEBUG
}
