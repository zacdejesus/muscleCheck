package com.zadkiel.musclecheck.domain.coach

import com.zadkiel.musclecheck.domain.model.MuscleEntry

/**
 * One suggested training day: exactly two of the user's gym groups, with example exercises.
 * Port of the iOS `RoutineSuggestion`. Exercises are read-only guidance, never tracked.
 */
data class RoutineSuggestion(
    /** Short label for the day, e.g. "Push", "Piernas". */
    val focus: String,
    /** Exactly two blocks, validated when the model's answer is resolved. */
    val blocks: List<Block>,
    /** One short sentence on why this day was suggested. */
    val rationale: String,
) {
    data class Block(
        /** Display name of one of the user's existing gym groups. */
        val groupName: String,
        val exercises: List<String>,
    )
}

/**
 * The model's answer before it is checked against the user's groups: what the JSON schema
 * asks for, nothing more. Kept free of any SDK type so the checks run in JVM tests.
 */
data class CoachAnswer(
    val blocks: List<Block>,
    val focus: String,
    val rationale: String,
) {
    data class Block(
        /** Index into the numbered group list sent in the prompt. */
        val groupIndex: Int,
        /** The group's name as the model copied it, checked against [groupIndex]. */
        val groupName: String,
        val exercises: List<String>,
    )
}

/** The model answered, but not with a full day of two valid groups. */
class InvalidCoachAnswerException(message: String) : Exception(message)

/** Which model wrote a suggestion. [id] is the analytics value. */
enum class CoachEngine(val id: String) {
    GEMINI("gemini"),
    ON_DEVICE("on_device"),
}

/** Why the cloud model didn't answer. Same values as the iOS `CoachFallbackReason`. */
enum class CoachFallbackReason(val id: String) {
    UNAVAILABLE("unavailable"),
    QUOTA("quota"),
    NETWORK("network"),
    SERVICE("service"),
    TIMEOUT("timeout"),
    INVALID("invalid"),
    REJECTED("rejected"),
    OTHER("other"),
}

data class CoachResult(
    val suggestion: RoutineSuggestion,
    val engine: CoachEngine,
    /** Set only when the on-device model answered. */
    val fallbackReason: CoachFallbackReason? = null,
)

/** One model that can write a suggestion. */
interface CoachModel {
    /**
     * One suggested day from the already-eligible gym groups, written in [language]
     * ("es", "en", "fr" or "it"). Throws when the model can't answer, or when the answer
     * fails the checks ([InvalidCoachAnswerException]).
     */
    suspend fun suggest(eligible: List<MuscleEntry>, language: String): RoutineSuggestion
}

/** A model that lives on the phone, so it may be missing or still to be downloaded. */
interface OnDeviceCoachModel : CoachModel {
    /** Whether it can answer right now. Never throws because the device lacks a model. */
    suspend fun isReady(): Boolean

    /** Gets the model onto the phone when the device supports it. Best effort. */
    suspend fun prepare()
}

/**
 * What the coach view model needs from the model layer, equivalent of the iOS
 * `RoutineSuggesting` protocol. [CloudFirstRoutineSuggester] is the real one.
 */
interface RoutineSuggester {
    suspend fun suggest(eligible: List<MuscleEntry>, language: String): CoachResult

    suspend fun prepare() {}
}

/**
 * Turns a raw [answer] into a suggestion over [eligible], the list the prompt numbered.
 * Drops blocks whose copied name disagrees with their index, then out-of-range and
 * duplicate indices; anything short of two groups is rejected, because the focus line was
 * written for two.
 */
fun CoachAnswer.resolve(eligible: List<MuscleEntry>): RoutineSuggestion {
    val names = eligible.map { it.name }
    val checked = blocks.filter {
        WorkoutEligibility.echoedNameMatches(it.groupName, it.groupIndex, names)
    }
    val resolved = WorkoutEligibility.resolveBlocks(
        checked.map { it.groupIndex to it.exercises },
        eligible,
    )
    if (resolved.size != 2) {
        throw InvalidCoachAnswerException("Expected 2 valid groups, got ${resolved.size}")
    }
    return RoutineSuggestion(focus = focus.trim(), blocks = resolved, rationale = rationale.trim())
}
