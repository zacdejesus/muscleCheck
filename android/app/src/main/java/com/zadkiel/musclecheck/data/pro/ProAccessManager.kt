package com.zadkiel.musclecheck.data.pro

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf

/** The three purchasable tiers — mirrors the iOS `PackageType`. */
enum class ProPackage { MONTHLY, YEARLY, LIFETIME }

/**
 * Source of truth for the user's Pro entitlement and the purchase flow.
 *
 * The rest of the app talks only to this interface (the Android mirror of the
 * iOS `StoreManagerProtocol` seam): [RevenueCatProAccessManager] in the store, and
 * [LocalProAccessManager] in debug builds without a RevenueCat key (see [ProStore]).
 */
interface ProAccessManager {
    /** Whether the current user has an active Pro entitlement. */
    val isPro: Flow<Boolean>

    /** True while a purchase or restore is in flight. */
    val isLoading: Flow<Boolean>

    /**
     * The store's localized price per package. Empty (or missing a package) until the store
     * answers, or when there's no store: the paywall falls back to its list prices then.
     */
    val prices: Flow<Map<ProPackage, String>> get() = flowOf(emptyMap())

    /**
     * Buys [pkg]; grants the entitlement on success, throws [ProPurchaseException] on failure.
     * Returns without an error when the user cancels.
     */
    suspend fun purchase(pkg: ProPackage)

    /** Re-applies a previously-bought entitlement. */
    suspend fun restore()
}

class ProPurchaseException(message: String) : Exception(message)
