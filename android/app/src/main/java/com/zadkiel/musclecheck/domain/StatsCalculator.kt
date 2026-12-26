package com.zadkiel.musclecheck.domain

import com.zadkiel.musclecheck.domain.model.MuscleEntry
import java.time.LocalDate

data class MuscleFrequency(val muscle: String, val count: Int)

/** Pure functions behind History's summary and the History PDF. Mirrors iOS `StatsCalculator`. */
object StatsCalculator {

    /**
     * Unique training days per muscle, sorted by count descending.
     * @param range only days inside it count, both ends included; null = all time.
     */
    fun frequencyByMuscle(
        entries: List<MuscleEntry>,
        range: ClosedRange<LocalDate>? = null,
    ): List<MuscleFrequency> =
        entries
            .map { entry ->
                val days = entry.sessions.map { it.date }.filter { range == null || it in range }
                MuscleFrequency(entry.name, days.distinct().size)
            }
            .filter { it.count > 0 }
            .sortedByDescending { it.count }

    /** Total unique days trained across all history. */
    fun totalDaysTrained(entries: List<MuscleEntry>): Int =
        StreakCalculator.uniqueTrainingDays(entries).size

    /**
     * Average unique training days per week over the last [numberOfWeeks] calendar weeks, the
     * current one included (it counts as a full week, so the figure ramps up as it fills).
     */
    fun averageTrainingDaysPerWeek(
        entries: List<MuscleEntry>,
        numberOfWeeks: Int = 8,
        today: LocalDate = LocalDate.now(),
    ): Double {
        if (numberOfWeeks <= 0) return 0.0
        val currentWeekStart = AppWeek.startOfWeek(today)
        val window = currentWeekStart.minusWeeks((numberOfWeeks - 1).toLong())..currentWeekStart.plusDays(6)
        val days = entries.asSequence()
            .flatMap { it.sessions.asSequence() }
            .map { it.date }
            .filter { it in window }
            .distinct()
            .count()
        return days.toDouble() / numberOfWeeks
    }
}
