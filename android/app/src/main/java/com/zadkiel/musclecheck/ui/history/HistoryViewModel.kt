package com.zadkiel.musclecheck.ui.history

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.zadkiel.musclecheck.data.prefs.UserPreferencesRepository
import com.zadkiel.musclecheck.data.pro.ProAccessManager
import com.zadkiel.musclecheck.data.repository.MuscleRepository
import com.zadkiel.musclecheck.domain.HistoryReport
import com.zadkiel.musclecheck.domain.MonthCalendarCalculator
import com.zadkiel.musclecheck.domain.MuscleFrequency
import com.zadkiel.musclecheck.domain.StatsCalculator
import com.zadkiel.musclecheck.domain.model.CustomCategory
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import com.zadkiel.musclecheck.domain.model.WeightUnit
import com.zadkiel.musclecheck.ui.history.export.HistoryPdfWriter
import com.zadkiel.musclecheck.ui.history.export.HistoryShareRequest
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale
import javax.inject.Inject

/** What History's summary cards and "What you train most" show, all time. */
data class HistorySummary(
    val totalDaysTrained: Int = 0,
    /** Over the last 8 weeks, current one included. */
    val averageDaysPerWeek: Double = 0.0,
    val muscleFrequency: List<MuscleFrequency> = emptyList(),
) {
    /** Whether anything was ever logged; the summary and "What you train most" hide until then. */
    val hasTrainingData: Boolean get() = totalDaysTrained > 0

    companion object {
        fun from(entries: List<MuscleEntry>, today: LocalDate = LocalDate.now()) = HistorySummary(
            totalDaysTrained = StatsCalculator.totalDaysTrained(entries),
            averageDaysPerWeek = StatsCalculator.averageTrainingDaysPerWeek(entries, today = today),
            muscleFrequency = StatsCalculator.frequencyByMuscle(entries),
        )
    }
}

data class HistoryUiState(
    val entries: List<MuscleEntry> = emptyList(),
    /** Computed when the entries change, not on every selection change or recomposition. */
    val summary: HistorySummary = HistorySummary(),
    val isPro: Boolean = false,
    val customCategories: List<CustomCategory> = emptyList(),
    val weightUnit: WeightUnit = WeightUnit.KG,
    val selectedDate: LocalDate = LocalDate.now(),
    val displayedMonth: LocalDate = LocalDate.now(),
    val isCalendarExpanded: Boolean = false,
) {
    val weeks get() = MonthCalendarCalculator.monthMatrix(displayedMonth)
    val selectedWeek get() = MonthCalendarCalculator.weekRow(selectedDate)
    val intensityByDay get() = MonthCalendarCalculator.muscleCountByDay(entries)
    val monthTrainedCount get() = MonthCalendarCalculator.trainedDayCount(displayedMonth, entries)
    val weekBreakdown get() = MonthCalendarCalculator.weekBreakdown(selectedDate, entries)

    /** "Junio 2026" — capitalized for the header. */
    val monthTitle: String
        get() = DateTimeFormatter.ofPattern("LLLL yyyy", Locale.getDefault())
            .format(displayedMonth)
            .replaceFirstChar { if (it.isLowerCase()) it.titlecase(Locale.getDefault()) else it.toString() }

    /** "junio" — lowercase, used mid-sentence in the month summary caption. */
    val monthName: String
        get() = DateTimeFormatter.ofPattern("LLLL", Locale.getDefault()).format(displayedMonth)
}

@HiltViewModel
class HistoryViewModel @Inject constructor(
    repository: MuscleRepository,
    prefs: UserPreferencesRepository,
    proAccess: ProAccessManager,
    private val pdfWriter: HistoryPdfWriter,
) : ViewModel() {

    private val selection = MutableStateFlow(
        Triple(LocalDate.now(), LocalDate.now(), false) // selectedDate, displayedMonth, isExpanded
    )

    val uiState: StateFlow<HistoryUiState> = combine(
        repository.entries.map { it to HistorySummary.from(it) },
        repository.customCategories,
        prefs.weightUnit,
        selection,
        proAccess.isPro,
    ) { (entries, summary), custom, unit, (selected, month, expanded), isPro ->
        HistoryUiState(
            entries = entries,
            summary = summary,
            isPro = isPro,
            customCategories = custom,
            weightUnit = unit,
            selectedDate = selected,
            displayedMonth = month,
            isCalendarExpanded = expanded,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), HistoryUiState())

    fun select(day: LocalDate) {
        val (_, month, _) = selection.value
        // Tapping a leading/trailing day follows it into its month; picking a day
        // collapses back to its week (Calendar.app behavior).
        val newMonth = if (YearMonth.from(day) != YearMonth.from(month)) day else month
        selection.value = Triple(day, newMonth, false)
    }

    fun goToPreviousMonth() = shiftMonth(-1)
    fun goToNextMonth() = shiftMonth(1)

    private fun shiftMonth(value: Long) {
        val (selected, month, expanded) = selection.value
        selection.value = Triple(selected, month.plusMonths(value), expanded)
    }

    fun goToPreviousWeek() = shiftSelectedWeek(-1)
    fun goToNextWeek() = shiftSelectedWeek(1)

    /** Moves the collapsed view a week at a time, keeping the header label in step. */
    private fun shiftSelectedWeek(value: Long) {
        val (selected, _, expanded) = selection.value
        val next = selected.plusWeeks(value)
        selection.value = Triple(next, next, expanded)
    }

    fun toggleCalendarExpanded() {
        val (selected, month, expanded) = selection.value
        // Expanding shows the month around the selected day.
        selection.value = Triple(selected, if (!expanded) selected else month, !expanded)
    }

    // MARK: - PDF export (Pro; the screen sends free users to the paywall)

    private val _shareRequest = MutableStateFlow<HistoryShareRequest?>(null)

    /** A written PDF for the screen to hand to the chooser, then clear with [shareHandled]. */
    val shareRequest: StateFlow<HistoryShareRequest?> = _shareRequest.asStateFlow()

    private val _exportFailed = MutableStateFlow(false)
    val exportFailed: StateFlow<Boolean> = _exportFailed.asStateFlow()

    fun export(from: LocalDate, through: LocalDate) {
        val report = HistoryReport(uiState.value.entries, from, through)
        viewModelScope.launch {
            try {
                val uri = withContext(Dispatchers.IO) { pdfWriter.write(report) }
                _shareRequest.value = HistoryShareRequest(uri, report.dayCount)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _exportFailed.value = true
            }
        }
    }

    fun shareHandled() {
        _shareRequest.value = null
    }

    fun exportErrorShown() {
        _exportFailed.value = false
    }
}
