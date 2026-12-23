package com.zadkiel.musclecheck.domain.coach

import com.zadkiel.musclecheck.domain.model.MuscleEntry
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Recent history of the eligible groups, for the cloud prompt. The model uses it to choose
 * between coherent pairs and explain the choice; the hard rotation rule stays in
 * [WorkoutEligibility]. Port of the iOS `CoachHistory`: data, not text.
 */
object CoachHistory {

    /** How far back the model sees, in calendar days. */
    const val WINDOW_DAYS = 28

    data class Line(
        /** Position in the list sent to the model: the index it answers with. */
        val index: Int,
        val name: String,
        /** Days since the last session; null when not trained within the window. */
        val daysSinceLast: Int?,
        val sessionsInWindow: Int,
    )

    /** One line per group, in order, so each index matches the numbered list. */
    fun lines(groups: List<MuscleEntry>, today: LocalDate = LocalDate.now()): List<Line> =
        groups.mapIndexed { index, entry ->
            val inWindow = entry.sessions.count {
                ChronoUnit.DAYS.between(it.date, today) in 0 until WINDOW_DAYS
            }
            val daysSinceLast = WorkoutEligibility.restDaysSinceLastSession(entry, today)
                ?.takeIf { it < WINDOW_DAYS }
            Line(index, entry.name, daysSinceLast, inWindow)
        }
}
