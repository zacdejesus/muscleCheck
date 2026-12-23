package com.zadkiel.musclecheck.ui.home.coach

import android.util.Log
import com.zadkiel.musclecheck.analytics.AnalyticsEvent
import com.zadkiel.musclecheck.analytics.AnalyticsTracker
import com.zadkiel.musclecheck.domain.coach.RoutineSuggester
import com.zadkiel.musclecheck.domain.coach.RoutineSuggestion
import com.zadkiel.musclecheck.domain.coach.WorkoutEligibility
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.time.LocalDate
import kotlin.time.TimeSource

data class CoachUiState(
    val suggestion: RoutineSuggestion? = null,
    val isGenerating: Boolean = false,
    val failed: Boolean = false,
    /** "Suggest another" found no other pair for today; the current suggestion stays. */
    val noOtherOption: Boolean = false,
)

/**
 * The coach's rules, port of the iOS `RoutineCoachViewModel`: rotation and exclusions are
 * resolved in code before each request, and the model only picks a coherent pair. Plain
 * class so the rules run in JVM tests; [CoachViewModel] owns its lifetime.
 */
class RoutineCoach(
    private val suggester: RoutineSuggester,
    private val analytics: AnalyticsTracker,
    private val today: () -> LocalDate = { LocalDate.now() },
) {
    private val _state = MutableStateFlow(CoachUiState())
    val state: StateFlow<CoachUiState> = _state.asStateFlow()

    /** Groups of the last suggestion, excluded on "Suggest another" to force a new day. */
    private var lastSuggestedGroups: Set<String> = emptySet()

    suspend fun generate(entries: List<MuscleEntry>, language: String, regenerate: Boolean) {
        val excluded = if (regenerate) lastSuggestedGroups else emptySet()
        val eligible = WorkoutEligibility.eligibleGymGroups(entries, excluded, today = today())

        // With fewer than 2 groups left, eligibleGymGroups falls back to every gym group,
        // the excluded ones included, and the model could only repeat the same day.
        val noOther = regenerate && _state.value.suggestion != null && eligible.any { it.name in excluded }
        _state.update { it.copy(noOtherOption = noOther) }
        if (noOther) return

        if (eligible.size < 2) {
            _state.update { it.copy(isGenerating = false, failed = true) }
            return
        }

        _state.update { it.copy(isGenerating = true, failed = false) }
        val start = TimeSource.Monotonic.markNow()
        try {
            val result = suggester.suggest(eligible, language)
            val suggestion = result.suggestion
            analytics.track(
                AnalyticsEvent.CoachGenerated(
                    engine = result.engine,
                    fallbackReason = result.fallbackReason,
                    latencyMillis = start.elapsedNow().inWholeMilliseconds,
                ),
            )
            lastSuggestedGroups = suggestion.blocks.map { it.groupName }.toSet()
            _state.update { it.copy(suggestion = suggestion, isGenerating = false) }
        } catch (e: CancellationException) {
            _state.update { it.copy(isGenerating = false) }
            throw e
        } catch (e: Exception) {
            // App Check, quota, network, or an answer that failed the checks. The previous
            // suggestion, if any, stays on screen.
            runCatching { Log.w(TAG, "Coach suggestion failed: ${e.javaClass.simpleName}", e) }
            _state.update { it.copy(isGenerating = false, failed = true) }
        }
    }

    private companion object {
        const val TAG = "Coach"
    }
}
