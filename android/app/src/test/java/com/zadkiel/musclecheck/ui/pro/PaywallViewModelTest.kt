package com.zadkiel.musclecheck.ui.pro

import com.zadkiel.musclecheck.data.pro.ProAccessManager
import com.zadkiel.musclecheck.data.pro.ProPackage
import com.zadkiel.musclecheck.data.pro.ProPurchaseException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class PaywallViewModelTest {

    /** Records the purchase call and lets a test force a failure. */
    private class FakeProAccessManager(private val failWith: String? = null) : ProAccessManager {
        val proFlag = MutableStateFlow(false)
        var lastPurchased: ProPackage? = null
        override val isPro: Flow<Boolean> = proFlag.asStateFlow()
        override val isLoading: Flow<Boolean> = MutableStateFlow(false).asStateFlow()
        val storePrices = MutableStateFlow<Map<ProPackage, String>>(emptyMap())
        override val prices: Flow<Map<ProPackage, String>> = storePrices.asStateFlow()

        override suspend fun purchase(pkg: ProPackage) {
            failWith?.let { throw ProPurchaseException(it) }
            lastPurchased = pkg
            proFlag.value = true
        }

        override suspend fun restore() {}
    }

    private val dispatcher = StandardTestDispatcher()

    @Before fun setUp() = Dispatchers.setMain(dispatcher)
    @After fun tearDown() = Dispatchers.resetMain()

    @Test
    fun `defaults to the yearly package`() {
        val vm = PaywallViewModel(FakeProAccessManager())
        assertEquals(ProPackage.YEARLY, vm.selectedPackage.value)
    }

    @Test
    fun `purchase buys the selected package and grants pro`() = runTest(dispatcher) {
        val fake = FakeProAccessManager()
        val vm = PaywallViewModel(fake)

        vm.select(ProPackage.MONTHLY)
        vm.purchase()
        advanceUntilIdle()

        assertEquals(ProPackage.MONTHLY, fake.lastPurchased)
        assertTrue(fake.proFlag.value)
        assertNull(vm.error.value)
    }

    @Test
    fun `purchase failure surfaces the error message`() = runTest(dispatcher) {
        val vm = PaywallViewModel(FakeProAccessManager(failWith = "boom"))

        vm.purchase()
        advanceUntilIdle()

        assertEquals("boom", vm.error.value)
    }

    @Test
    fun `clearError resets the error`() = runTest(dispatcher) {
        val vm = PaywallViewModel(FakeProAccessManager(failWith = "boom"))
        vm.purchase()
        advanceUntilIdle()

        vm.clearError()

        assertNull(vm.error.value)
    }

    @Test
    fun `prices follow the store, so the paywall shows them once they load`() = runTest(dispatcher) {
        val fake = FakeProAccessManager()
        val vm = PaywallViewModel(fake)
        val collector = backgroundScope.launch { vm.prices.collect {} }
        advanceUntilIdle()
        assertEquals(emptyMap<ProPackage, String>(), vm.prices.value)

        fake.storePrices.value = mapOf(ProPackage.YEARLY to "14,99 €")
        advanceUntilIdle()

        assertEquals("14,99 €", vm.prices.value[ProPackage.YEARLY])
        assertNull(vm.prices.value[ProPackage.MONTHLY])
        collector.cancel()
    }
}
