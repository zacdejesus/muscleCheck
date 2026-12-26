package com.zadkiel.musclecheck.domain

import com.zadkiel.musclecheck.domain.model.MuscleEntry
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * What the History PDF shows for a user-picked range of days. Pure data built from the
 * entries, so the numbers are tested without drawing anything. Mirrors iOS `HistoryReport`.
 */
class HistoryReport(entries: List<MuscleEntry>, from: LocalDate, through: LocalDate) {

    /** One calendar week (Monday first) that overlaps the range. */
    data class Week(
        val start: LocalDate,
        /** Distinct days trained inside the range: a week cut by the range's edge only counts its days in range. */
        val daysTrained: Int,
        /** Groups trained that week, most days first, then by name. */
        val groups: List<String>,
    )

    /** First day of the range. The order of the arguments doesn't matter. */
    val firstDay: LocalDate = minOf(from, through)

    /** Last day of the range, inclusive. */
    val lastDay: LocalDate = maxOf(from, through)

    val daysTrained: Int
    val muscleFrequency: List<MuscleFrequency>

    /** Oldest first. */
    val weeks: List<Week>

    /** Calendar weeks the range touches, partial ones included. */
    val weekCount: Int get() = weeks.size

    val averageDaysPerWeek: Double get() = if (weeks.isEmpty()) 0.0 else daysTrained.toDouble() / weeks.size

    /** Days the range covers, both ends included. */
    val dayCount: Int get() = ChronoUnit.DAYS.between(firstDay, lastDay).toInt() + 1

    val hasTrainingData: Boolean get() = daysTrained > 0

    init {
        val range = firstDay..lastDay
        // Day → groups trained that day, only inside the range.
        val groupsByDay = mutableMapOf<LocalDate, MutableSet<String>>()
        for (entry in entries) {
            for (session in entry.sessions) {
                if (session.date in range) groupsByDay.getOrPut(session.date) { mutableSetOf() }.add(entry.name)
            }
        }
        daysTrained = groupsByDay.size
        muscleFrequency = StatsCalculator.frequencyByMuscle(entries, range)

        weeks = generateSequence(AppWeek.startOfWeek(firstDay)) { it.plusWeeks(1) }
            .takeWhile { !it.isAfter(lastDay) }
            .map { start ->
                val days = groupsByDay.filterKeys { !it.isBefore(start) && it.isBefore(start.plusWeeks(1)) }
                val dayCountByGroup = days.values.flatten().groupingBy { it }.eachCount()
                Week(
                    start = start,
                    daysTrained = days.size,
                    groups = dayCountByGroup.entries
                        .sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key })
                        .map { it.key },
                )
            }
            .toList()
    }

    companion object {
        /** The range a fresh export starts on: the last four weeks, today included. */
        fun defaultRange(today: LocalDate = LocalDate.now()): ClosedRange<LocalDate> =
            today.minusDays(27)..today

        /** The first day anything was logged, for the "All time" preset. */
        fun firstTrainingDay(entries: List<MuscleEntry>): LocalDate? =
            entries.flatMap { e -> e.sessions.map { it.date } }.minOrNull()
    }
}

/** How the History PDF splits into pages. */
sealed interface HistoryReportPage {
    /** Header, range totals and "What you train most". */
    data object Overview : HistoryReportPage

    /** A slice of the week-by-week table, by index into [HistoryReport.weeks]. */
    data class Weeks(val range: IntRange) : HistoryReportPage

    companion object {
        const val WEEKS_PER_PAGE = 16

        /** Bars beyond this don't fit the overview; the table lists every group anyway. */
        const val MAX_CHART_BARS = 10

        /** The overview, then as many table pages as needed. Nothing logged = one page that says so. */
        fun pagesFor(report: HistoryReport): List<HistoryReportPage> {
            if (!report.hasTrainingData) return listOf(Overview)
            val count = report.weeks.size
            return listOf(Overview) + (0 until count step WEEKS_PER_PAGE).map {
                Weeks(it until minOf(it + WEEKS_PER_PAGE, count))
            }
        }
    }
}
