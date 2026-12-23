package com.zadkiel.musclecheck.coach

import com.zadkiel.musclecheck.analytics.AnalyticsEvent
import com.zadkiel.musclecheck.data.coach.geminiFallbackReason
import com.zadkiel.musclecheck.domain.coach.CloudFirstRoutineSuggester
import com.zadkiel.musclecheck.domain.coach.CoachEngine
import com.zadkiel.musclecheck.domain.coach.CoachFallbackReason
import com.zadkiel.musclecheck.domain.coach.CoachModel
import com.zadkiel.musclecheck.domain.coach.CoachUnavailableException
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import com.zadkiel.musclecheck.domain.coach.OnDeviceCoachModel
import com.zadkiel.musclecheck.domain.coach.RoutineSuggestion
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.UnknownHostException

@OptIn(ExperimentalCoroutinesApi::class)
class CloudFirstRoutineSuggesterTest {

    private fun day(focus: String) = RoutineSuggestion(focus, emptyList(), "Why")

    private class FakeOnDevice(
        private val ready: Boolean = true,
        private val answer: suspend () -> RoutineSuggestion,
    ) : OnDeviceCoachModel {
        var calls = 0
        override suspend fun isReady() = ready
        override suspend fun prepare() = Unit
        override suspend fun suggest(eligible: List<MuscleEntry>, language: String): RoutineSuggestion {
            calls++
            return answer()
        }
    }

    private fun coach(onDevice: OnDeviceCoachModel, cloud: suspend () -> RoutineSuggestion) =
        CloudFirstRoutineSuggester(
            object : CoachModel {
                override suspend fun suggest(eligible: List<MuscleEntry>, language: String) = cloud()
            },
            onDevice,
            ::geminiFallbackReason,
        )

    @Test
    fun `the cloud answers and the on-device model is never asked`() = runTest {
        val onDevice = FakeOnDevice { day("local") }
        val result = coach(onDevice) { day("cloud") }.suggest(emptyList(), "en")
        assertEquals("cloud", result.suggestion.focus)
        assertEquals(CoachEngine.GEMINI, result.engine)
        assertNull(result.fallbackReason)
        assertEquals(0, onDevice.calls)
    }

    @Test
    fun `offline, the on-device model answers`() = runTest {
        val result = coach(FakeOnDevice { day("local") }) { throw RuntimeException(UnknownHostException()) }
            .suggest(emptyList(), "en")
        assertEquals(CoachEngine.ON_DEVICE, result.engine)
        assertEquals(CoachFallbackReason.NETWORK, result.fallbackReason)
    }

    @Test
    fun `a slow cloud hands over after 6 seconds`() = runTest {
        val result = coach(FakeOnDevice { day("local") }) { awaitCancellation() }.suggest(emptyList(), "en")
        assertEquals(CoachFallbackReason.TIMEOUT, result.fallbackReason)
        assertEquals(6_000L, currentTime)
    }

    @Test
    fun `a cancelled firebase task counts as a failed request`() = runTest {
        val result = coach(FakeOnDevice { day("local") }) { throw CancellationException("task") }
            .suggest(emptyList(), "en")
        assertEquals(CoachEngine.ON_DEVICE, result.engine)
    }

    @Test
    fun `without an on-device model the cloud error comes out and the cloud gets 20 seconds`() = runTest {
        val onDevice = FakeOnDevice(ready = false) { day("local") }
        val error = runCatching { coach(onDevice) { awaitCancellation() }.suggest(emptyList(), "en") }.exceptionOrNull()
        assertTrue(error is CoachUnavailableException)
        assertEquals(20_000L, currentTime)
        assertEquals(0, onDevice.calls)
    }

    @Test
    fun `when both fail the error keeps the two causes`() = runTest {
        val cloudError = InvalidCoachAnswerException("cloud")
        val error = runCatching {
            coach(FakeOnDevice { throw InvalidCoachAnswerException("local") }) { throw cloudError }
                .suggest(emptyList(), "en")
        }.exceptionOrNull()!!
        // Coroutines may copy exceptions to recover stack traces, so compare messages.
        assertEquals("cloud", error.cause!!.message)
        assertEquals("local", error.suppressed.single().message)
    }

    @Test
    fun `closing the screen doesn't start the on-device model`() = runTest {
        val onDevice = FakeOnDevice { day("local") }
        val job = launch { coach(onDevice) { awaitCancellation() }.suggest(emptyList(), "en") }
        runCurrent()
        job.cancel()
        job.join()
        assertEquals(0, onDevice.calls)
    }

    @Test
    fun `fallback reasons`() {
        assertEquals(CoachFallbackReason.INVALID, geminiFallbackReason(InvalidCoachAnswerException("x")))
        assertEquals(CoachFallbackReason.OTHER, geminiFallbackReason(IllegalStateException()))
    }

    @Test
    fun `the event carries the reason only on device`() {
        val local = AnalyticsEvent.CoachGenerated(CoachEngine.ON_DEVICE, CoachFallbackReason.QUOTA, 100)
        assertEquals("on_device", local.parameters["engine"])
        assertEquals("quota", local.parameters["fallback_reason"])
        assertFalse("fallback_reason" in AnalyticsEvent.CoachGenerated(CoachEngine.GEMINI, null, 100).parameters)
    }
}
