package com.zadkiel.musclecheck.data.coach

import android.content.Context
import android.net.ConnectivityManager
import android.util.Log
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import com.zadkiel.musclecheck.domain.coach.CoachPrompts
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import com.zadkiel.musclecheck.domain.coach.OnDeviceCoachModel
import com.zadkiel.musclecheck.domain.coach.RoutineSuggestion
import com.zadkiel.musclecheck.domain.coach.WorkoutEligibility
import com.zadkiel.musclecheck.domain.coach.resolve
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import javax.inject.Inject
import javax.inject.Singleton

/**
 * The coach's on-device model: Gemini Nano through ML Kit and Android's AICore. Free, works
 * offline and nothing leaves the phone, but only some phones have it.
 */
@Singleton
class NanoRoutineSuggester @Inject constructor(
    @ApplicationContext private val context: Context,
) : OnDeviceCoachModel {

    private val model by lazy { Generation.getClient() }

    override suspend fun isReady(): Boolean = status() == FeatureStatus.AVAILABLE

    /** Downloads the model on unmetered networks only: it's large and just a fallback. */
    override suspend fun prepare() {
        if (status() != FeatureStatus.DOWNLOADABLE || isMetered()) return
        try {
            model.download().collect {
                if (it is DownloadStatus.DownloadFailed) Log.w(TAG, "Gemini Nano download failed", it.e)
            }
        } catch (e: Exception) {
            currentCoroutineContext().ensureActive()
            Log.w(TAG, "Gemini Nano download failed", e)
        }
    }

    override suspend fun suggest(eligible: List<MuscleEntry>, language: String): RoutineSuggestion {
        // The model's indices refer to this list, not to [eligible].
        val groups = WorkoutEligibility.groupsForToday(eligible)
        val prompt = CoachPrompts.onDevicePrompt(groups.map { it.name }, language)
        val request = generateContentRequest(TextPart(prompt)) {
            temperature = 0.7f
            maxOutputTokens = 512
        }
        val text = model.generateContent(request).candidates.firstOrNull()?.text
            ?: throw InvalidCoachAnswerException("Empty response")
        return CoachAnswerJson.parse(text).resolve(groups)
    }

    /** Phones without AICore may throw instead of answering: same thing, no model. */
    private suspend fun status(): Int = try {
        model.checkStatus()
    } catch (e: Exception) {
        currentCoroutineContext().ensureActive()
        FeatureStatus.UNAVAILABLE
    }

    private fun isMetered(): Boolean =
        context.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered

    private companion object {
        const val TAG = "Coach"
    }
}
