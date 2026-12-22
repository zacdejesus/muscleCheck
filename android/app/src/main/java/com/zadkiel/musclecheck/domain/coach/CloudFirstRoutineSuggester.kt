package com.zadkiel.musclecheck.domain.coach

import com.zadkiel.musclecheck.domain.model.MuscleEntry
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withTimeoutOrNull

/**
 * The cloud model when it can answer, the on-device one otherwise: same order as the iOS
 * `MuscleCheckAI.suggestWorkout`. Most Android phones have no on-device model; there the
 * cloud error reaches the caller.
 */
class CloudFirstRoutineSuggester(
    private val cloud: CoachModel,
    private val onDevice: OnDeviceCoachModel,
    private val fallbackReason: (Throwable) -> CoachFallbackReason,
) : RoutineSuggester {

    override suspend fun suggest(eligible: List<MuscleEntry>, language: String): CoachResult {
        val hasFallback = onDevice.isReady()
        val cloudError = try {
            val timeout = if (hasFallback) CLOUD_TIMEOUT_WITH_FALLBACK_MILLIS else CLOUD_TIMEOUT_MILLIS
            val suggestion = withTimeoutOrNull(timeout) { cloud.suggest(eligible, language) }
            if (suggestion != null) return CoachResult(suggestion, CoachEngine.GEMINI)
            CoachTimeoutException()
        } catch (e: Exception) {
            // Our own cancellation goes up. A cancelled Firebase task also throws
            // CancellationException, and that one is just a failed request.
            currentCoroutineContext().ensureActive()
            e
        }
        if (!hasFallback) throw CoachUnavailableException(cloudError)

        val reason = if (cloudError is CoachTimeoutException) CoachFallbackReason.TIMEOUT else fallbackReason(cloudError)
        try {
            val suggestion = withTimeoutOrNull(ON_DEVICE_TIMEOUT_MILLIS) { onDevice.suggest(eligible, language) }
                ?: throw CoachTimeoutException()
            return CoachResult(suggestion, CoachEngine.ON_DEVICE, reason)
        } catch (e: Exception) {
            currentCoroutineContext().ensureActive()
            throw CoachUnavailableException(cloudError).apply { addSuppressed(e) }
        }
    }

    override suspend fun prepare() = onDevice.prepare()

    companion object {
        /** With nothing to fall back on, a slow answer is better than none. */
        const val CLOUD_TIMEOUT_MILLIS = 20_000L

        /** Same as iOS: past this, the on-device model is the faster way to an answer. */
        const val CLOUD_TIMEOUT_WITH_FALLBACK_MILLIS = 6_000L
        const val ON_DEVICE_TIMEOUT_MILLIS = 20_000L
    }
}

private class CoachTimeoutException : Exception("The model didn't answer in time")

/** No model could answer. [cause] is the cloud error; the on-device one is suppressed. */
class CoachUnavailableException(cause: Throwable) : Exception("No coach model answered", cause)
