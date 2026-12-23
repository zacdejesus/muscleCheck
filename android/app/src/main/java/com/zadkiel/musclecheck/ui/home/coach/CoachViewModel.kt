package com.zadkiel.musclecheck.ui.home.coach

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.zadkiel.musclecheck.analytics.AnalyticsTracker
import com.zadkiel.musclecheck.data.repository.MuscleRepository
import com.zadkiel.musclecheck.domain.coach.RoutineSuggester
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import javax.inject.Inject

/**
 * Hosts [RoutineCoach] for the home screen. Free, like iOS: no Pro gate. The suggestion
 * lives as long as the home screen, so reopening the sheet doesn't pay for a new call;
 * unlike iOS there is no per-day disk cache yet.
 */
@HiltViewModel
class CoachViewModel @Inject constructor(
    private val repository: MuscleRepository,
    private val suggester: RoutineSuggester,
    analytics: AnalyticsTracker,
) : ViewModel() {

    private val coach = RoutineCoach(suggester, analytics)
    val state: StateFlow<CoachUiState> = coach.state

    private var job: Job? = null
    private var prepareJob: Job? = null

    /**
     * Opening the sheet generates only when there is nothing to show yet, and gets the
     * on-device model ready for the next time the cloud fails.
     */
    fun open(language: String) {
        if (prepareJob == null) prepareJob = viewModelScope.launch { suggester.prepare() }
        if (state.value.suggestion == null) generate(language, regenerate = false)
    }

    fun generate(language: String, regenerate: Boolean) {
        if (job?.isActive == true) return
        job = viewModelScope.launch {
            coach.generate(repository.entries.first(), language, regenerate)
        }
    }
}
