package com.zadkiel.musclecheck.data.pro

import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Bundle
import android.util.Log
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.Offering
import com.revenuecat.purchases.Package
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesException
import com.revenuecat.purchases.PurchasesTransactionException
import com.revenuecat.purchases.awaitCustomerInfo
import com.revenuecat.purchases.awaitOfferings
import com.revenuecat.purchases.awaitPurchase
import com.revenuecat.purchases.awaitRestore
import com.zadkiel.musclecheck.BuildConfig
import com.zadkiel.musclecheck.R
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.lang.ref.WeakReference
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Pro through RevenueCat and Play Billing. The Android twin of the iOS `StoreManager`: same
 * entitlement, same offering, packages picked by type (monthly, annual, lifetime).
 *
 * Configured when Hilt creates it, which [com.zadkiel.musclecheck.MuscleCheckApplication]
 * forces at launch, so the entitlement is known before any gated screen opens.
 */
@Singleton
class RevenueCatProAccessManager @Inject constructor(
    @ApplicationContext private val context: Context,
) : ProAccessManager {

    private val _isPro = MutableStateFlow(false)
    override val isPro: Flow<Boolean> = _isPro.asStateFlow()

    private val _isLoading = MutableStateFlow(false)
    override val isLoading: Flow<Boolean> = _isLoading.asStateFlow()

    private val _prices = MutableStateFlow<Map<ProPackage, String>>(emptyMap())
    override val prices: Flow<Map<ProPackage, String>> = _prices.asStateFlow()

    private var offering: Offering? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    // Play's purchase sheet needs an Activity. Tracking the resumed one here keeps the
    // ProAccessManager interface free of Android UI types (and the ViewModels testable).
    private var resumedActivity = WeakReference<Activity>(null)

    init {
        val application = context.applicationContext as Application
        application.registerActivityLifecycleCallbacks(ResumedActivityTracker())

        if (BuildConfig.DEBUG) Purchases.logLevel = com.revenuecat.purchases.LogLevel.DEBUG
        Purchases.configure(PurchasesConfiguration.Builder(application, ProStore.revenueCatApiKey).build())
        Purchases.sharedInstance.updatedCustomerInfoListener =
            com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener { _isPro.value = it.hasPro() }

        scope.launch {
            runCatching { _isPro.value = Purchases.sharedInstance.awaitCustomerInfo().hasPro() }
                .onFailure { Log.w(TAG, "Failed to check Pro status", it) }
            loadOffering()
        }
    }

    override suspend fun purchase(pkg: ProPackage) {
        // Last-chance fetch, so a failed load at launch doesn't block the sale (as on iOS).
        if (offering == null) loadOffering()
        val selected = offering?.packageFor(pkg)
            ?: throw ProPurchaseException(context.getString(R.string.store_error_no_offerings))
        val activity = resumedActivity.get()
            ?: throw ProPurchaseException(context.getString(R.string.store_error_no_activity))

        _isLoading.value = true
        try {
            val result = Purchases.sharedInstance.awaitPurchase(PurchaseParams.Builder(activity, selected).build())
            _isPro.value = result.customerInfo.hasPro()
        } catch (e: PurchasesTransactionException) {
            // Closing Play's sheet isn't an error worth a message.
            if (!e.userCancelled) throw ProPurchaseException(e.message ?: e.error.message)
        } catch (e: PurchasesException) {
            // RevenueCat's message says why (product unavailable, Play connection…): keep it,
            // a generic one made iOS production failures undiagnosable.
            throw ProPurchaseException(e.message ?: e.error.message)
        } finally {
            _isLoading.value = false
        }
    }

    override suspend fun restore() {
        _isLoading.value = true
        try {
            _isPro.value = Purchases.sharedInstance.awaitRestore().hasPro()
        } catch (e: PurchasesException) {
            throw ProPurchaseException(e.message ?: e.error.message)
        } finally {
            _isLoading.value = false
        }
    }

    private suspend fun loadOffering() {
        runCatching { Purchases.sharedInstance.awaitOfferings().current }
            .onSuccess { current ->
                offering = current
                _prices.value = ProPackage.entries.mapNotNull { pkg ->
                    current?.packageFor(pkg)?.let { pkg to it.product.price.formatted }
                }.toMap()
            }
            .onFailure { Log.w(TAG, "Failed to load offerings", it) }
    }

    private fun Offering.packageFor(pkg: ProPackage): Package? = when (pkg) {
        ProPackage.MONTHLY -> monthly
        ProPackage.YEARLY -> annual
        ProPackage.LIFETIME -> lifetime
    }

    private fun CustomerInfo.hasPro(): Boolean = entitlements[ENTITLEMENT_ID]?.isActive == true

    private inner class ResumedActivityTracker : Application.ActivityLifecycleCallbacks {
        override fun onActivityResumed(activity: Activity) {
            resumedActivity = WeakReference(activity)
        }

        override fun onActivityPaused(activity: Activity) {
            if (resumedActivity.get() === activity) resumedActivity = WeakReference(null)
        }

        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
        override fun onActivityStarted(activity: Activity) {}
        override fun onActivityStopped(activity: Activity) {}
        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
        override fun onActivityDestroyed(activity: Activity) {}
    }

    private companion object {
        const val TAG = "RevenueCatPro"

        /** Same entitlement as iOS (`StoreManager.entitlementID`). */
        const val ENTITLEMENT_ID = "MuscleCheck Pro"
    }
}
