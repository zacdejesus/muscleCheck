package com.zadkiel.musclecheck.domain.coach

import com.zadkiel.musclecheck.domain.model.ActivityCategory
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import com.zadkiel.musclecheck.domain.model.NameMatching
import com.zadkiel.musclecheck.domain.model.TargetMuscle
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Rotation and eligibility rules for the coach, ported from the iOS `WorkoutEligibility`.
 * The CODE decides which gym groups are eligible today; the model only picks a coherent
 * pair from them (docs/feature12-prompt-tuning.md).
 */
object WorkoutEligibility {

    /**
     * Gym groups eligible today: not trained within the last [restDays] days (with 1, not
     * today or yesterday). Never-trained groups are always eligible; [excluded] names are
     * dropped ("Suggest another").
     *
     * When fewer than 2 remain, the rotation can't be honored, so every gym group is
     * returned, most rested first, and the model still has a pair to choose from.
     */
    fun eligibleGymGroups(
        entries: List<MuscleEntry>,
        excluded: Set<String> = emptySet(),
        restDays: Int = 1,
        today: LocalDate = LocalDate.now(),
    ): List<MuscleEntry> {
        // One group per muscle: with "Chest" and "Pecho" both eligible the model could
        // offer them as a pair. The survivor is the one in use.
        val gym = onePerMuscle(entries.filter { it.category == ActivityCategory.GYM.id })

        val eligible = gym.filter { entry ->
            if (entry.name in excluded) return@filter false
            val rest = restDaysSinceLastSession(entry, today) ?: return@filter true
            rest > restDays
        }
        if (eligible.size >= 2) return eligible

        return gym.sortedByDescending { restDaysSinceLastSession(it, today) ?: Int.MAX_VALUE }
    }

    /**
     * The groups of today's training day, chosen in code: the day (push, pull, legs) of the
     * most rested group whose day has at least 2 groups in the list, most rested first. Ties
     * keep the input order. When no day has 2 groups, the whole list comes back.
     *
     * Only for the on-device model: on iOS the small model didn't choose a day well (it took
     * push whenever it was listed), but it did pick groups and exercises within one.
     */
    fun groupsForToday(
        eligible: List<MuscleEntry>,
        today: LocalDate = LocalDate.now(),
    ): List<MuscleEntry> {
        val rested = eligible.sortedByDescending { restDaysSinceLastSession(it, today) ?: Int.MAX_VALUE }
        val byDay = rested.groupBy { TargetMuscle.single(it.name)?.trainingDay }
        return rested.firstNotNullOfOrNull { entry ->
            TargetMuscle.single(entry.name)?.trainingDay
                ?.let { byDay.getValue(it) }
                ?.takeIf { it.size >= 2 }
        } ?: rested
    }

    /**
     * Maps the model's raw `(index, exercises)` pairs onto [eligible], dropping out-of-range
     * and duplicate indices, capping exercises at 3 and blocks at 2.
     */
    fun resolveBlocks(
        rawBlocks: List<Pair<Int, List<String>>>,
        eligible: List<MuscleEntry>,
    ): List<RoutineSuggestion.Block> {
        val seen = mutableSetOf<String>()
        val result = mutableListOf<RoutineSuggestion.Block>()
        for ((index, exercises) in rawBlocks) {
            val entry = eligible.getOrNull(index) ?: continue
            if (!seen.add(entry.name)) continue
            result += RoutineSuggestion.Block(
                groupName = entry.name,
                exercises = exercises.map { it.trim() }.filter { it.isNotEmpty() }.take(3),
            )
            if (result.size == 2) break
        }
        return result
    }

    /**
     * Whether the group name the model copied matches the group at the index it picked.
     * Tolerant of case, accents, spacing and trailing noise ("Legs: legs/abs" for "Legs"),
     * but the copied name must not be a better match for another listed group: "Chest &
     * triceps" under the index of "Chest" fails when both are listed.
     */
    fun echoedNameMatches(echoed: String, index: Int, eligibleNames: List<String>): Boolean {
        if (index !in eligibleNames.indices) return false
        val echo = normalized(echoed)
        val named = eligibleNames.indices
            .filter { isPrefixName(normalized(eligibleNames[it]), echo) }
            .maxByOrNull { normalized(eligibleNames[it]).length }
            ?: return false
        return normalized(eligibleNames[named]) == normalized(eligibleNames[index])
    }

    /** Calendar days from the group's last session to [today]; null when never trained. */
    fun restDaysSinceLastSession(entry: MuscleEntry, today: LocalDate): Int? {
        val last = entry.sessions.maxOfOrNull { it.date } ?: return null
        return ChronoUnit.DAYS.between(last, today).toInt()
    }

    /**
     * One group per muscle: where several groups name the same muscle (usually a preset in
     * two languages), keep the one in use (most recently trained, then more exercises).
     * Free-form and combined names pass through; input order is kept.
     */
    internal fun onePerMuscle(groups: List<MuscleEntry>): List<MuscleEntry> {
        val byMuscle = groups.groupBy { TargetMuscle.single(it.name) }
        val dropped = byMuscle
            .filterKeys { it != null }
            .values
            .filter { it.size > 1 }
            .flatMap { candidates ->
                val keep = candidates.maxWith(
                    compareBy<MuscleEntry> { it.sessions.maxOfOrNull { s -> s.date } ?: LocalDate.MIN }
                        .thenBy { it.exercises.size },
                )
                candidates.filter { it.id != keep.id }.map { it.id }
            }
            .toSet()
        return groups.filter { it.id !in dropped }
    }

    /** `name` equals `echo`, or starts it followed by a non-alphanumeric character. */
    private fun isPrefixName(name: String, echo: String): Boolean {
        if (name.isEmpty() || !echo.startsWith(name)) return false
        val next = echo.getOrNull(name.length) ?: return true
        return !next.isLetterOrDigit()
    }

    /** Case, accents and whitespace folded; punctuation kept, unlike [NameMatching.fold]. */
    private fun normalized(name: String): String =
        java.text.Normalizer.normalize(name.lowercase(), java.text.Normalizer.Form.NFD)
            .replace("\\p{Mn}+".toRegex(), "")
            .split(Regex("\\s+"))
            .filter { it.isNotEmpty() }
            .joinToString(" ")
}

/** The coach instructions' split of muscles into days that are trained together. */
enum class TrainingDay { PUSH, PULL, LEGS }

val TargetMuscle.trainingDay: TrainingDay
    get() = when (this) {
        TargetMuscle.CHEST, TargetMuscle.SHOULDERS, TargetMuscle.TRICEPS -> TrainingDay.PUSH
        TargetMuscle.BACK, TargetMuscle.BICEPS, TargetMuscle.FOREARMS -> TrainingDay.PULL
        TargetMuscle.LEGS, TargetMuscle.GLUTES, TargetMuscle.CALVES, TargetMuscle.CORE -> TrainingDay.LEGS
    }
