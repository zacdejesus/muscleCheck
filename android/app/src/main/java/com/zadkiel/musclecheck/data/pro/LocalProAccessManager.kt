package com.zadkiel.musclecheck.data.pro

import com.zadkiel.musclecheck.data.prefs.UserPreferencesRepository
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Local, DataStore-backed entitlement for debug builds without a RevenueCat key (see
 * [ProStore]): [purchase] grants Pro locally instead of charging, so the gate and the paywall
 * can be exercised without Play. Never used in a release build.
 */
@Singleton
class LocalProAccessManager @Inject constructor(
    private val prefs: UserPreferencesRepository,
) : ProAccessManager {

    override val isPro: Flow<Boolean> = prefs.isPro

    private val _isLoading = MutableStateFlow(false)
    override val isLoading: Flow<Boolean> = _isLoading.asStateFlow()

    override suspend fun purchase(pkg: ProPackage) {
        _isLoading.value = true
        try {
            prefs.setPro(true)
        } finally {
            _isLoading.value = false
        }
    }

    override suspend fun restore() {
        // No remote receipts in the local stub — restore keeps whatever is stored.
    }
}
