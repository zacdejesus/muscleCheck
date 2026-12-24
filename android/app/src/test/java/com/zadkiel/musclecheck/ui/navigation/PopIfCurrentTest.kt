package com.zadkiel.musclecheck.ui.navigation

import org.junit.Assert.assertEquals
import org.junit.Test

class PopIfCurrentTest {

    private val backStack = mutableListOf(Routes.HOME)

    private fun back(from: String) =
        popIfCurrent(from, backStack.lastOrNull()) { backStack.removeAt(backStack.lastIndex) }

    @Test
    fun `back closes the current screen`() {
        backStack += Routes.PROGRESS

        back(from = Routes.PROGRESS)

        assertEquals(listOf(Routes.HOME), backStack)
    }

    @Test
    fun `a second tap on back keeps Home on the stack`() {
        backStack += Routes.PROGRESS

        repeat(2) { back(from = Routes.PROGRESS) }

        assertEquals(listOf(Routes.HOME), backStack)
    }

    @Test
    fun `closing the paywall twice returns to the screen that opened it`() {
        backStack += listOf(Routes.PROGRESS, Routes.PAYWALL)

        repeat(2) { back(from = Routes.PAYWALL) }

        assertEquals(listOf(Routes.HOME, Routes.PROGRESS), backStack)
    }
}
