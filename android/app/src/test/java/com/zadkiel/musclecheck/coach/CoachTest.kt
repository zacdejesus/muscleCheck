package com.zadkiel.musclecheck.coach

import com.zadkiel.musclecheck.analytics.AnalyticsEvent
import com.zadkiel.musclecheck.analytics.AnalyticsTracker
import com.zadkiel.musclecheck.data.coach.CoachAnswerJson
import com.zadkiel.musclecheck.domain.coach.CoachAnswer
import com.zadkiel.musclecheck.domain.coach.CoachEngine
import com.zadkiel.musclecheck.domain.coach.CoachHistory
import com.zadkiel.musclecheck.domain.coach.CoachPrompts
import com.zadkiel.musclecheck.domain.coach.CoachResult
import com.zadkiel.musclecheck.domain.coach.InvalidCoachAnswerException
import com.zadkiel.musclecheck.domain.coach.RoutineSuggester
import com.zadkiel.musclecheck.domain.coach.RoutineSuggestion
import com.zadkiel.musclecheck.domain.coach.WorkoutEligibility
import com.zadkiel.musclecheck.domain.coach.resolve
import com.zadkiel.musclecheck.domain.model.ActivityCategory
import com.zadkiel.musclecheck.domain.model.MuscleEntry
import com.zadkiel.musclecheck.domain.model.WorkoutSession
import com.zadkiel.musclecheck.ui.home.coach.RoutineCoach
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate

/** Same cases as the iOS WorkoutEligibility, CoachHistory and RoutineCoachViewModel tests. */
class CoachTest {

    private val today = LocalDate.of(2026, 12, 21)

    private fun entry(
        name: String,
        vararg daysAgo: Long,
        category: String = ActivityCategory.GYM.id,
    ) = MuscleEntry(
        id = "e-$name",
        name = name,
        isChecked = false,
        weekOfYear = 1,
        year = 2026,
        dateCreated = Instant.EPOCH,
        category = category,
        icon = "figure.strengthtraining.traditional",
        sessions = daysAgo.map { WorkoutSession(id = "s-$name-$it", date = today.minusDays(it)) },
    )

    // MARK: - Eligibility

    @Test
    fun `groups trained today or yesterday are not eligible`() {
        val entries = listOf(entry("Chest", 0), entry("Back", 1), entry("Legs", 2), entry("Biceps"))
        val eligible = WorkoutEligibility.eligibleGymGroups(entries, today = today)
        assertEquals(listOf("Legs", "Biceps"), eligible.map { it.name })
    }

    @Test
    fun `only gym groups are eligible`() {
        val entries = listOf(entry("Chest"), entry("Yoga", category = "yoga"), entry("Back"))
        assertEquals(listOf("Chest", "Back"), WorkoutEligibility.eligibleGymGroups(entries, today = today).map { it.name })
    }

    @Test
    fun `with fewer than two rested groups every gym group comes back most rested first`() {
        val entries = listOf(entry("Chest", 0), entry("Back", 1), entry("Legs", 5))
        val eligible = WorkoutEligibility.eligibleGymGroups(entries, today = today)
        assertEquals(listOf("Legs", "Back", "Chest"), eligible.map { it.name })
    }

    @Test
    fun `the same muscle in two languages is offered once, the one in use`() {
        val entries = listOf(entry("Chest", 10), entry("Pecho", 4), entry("Back"))
        assertEquals(listOf("Pecho", "Back"), WorkoutEligibility.eligibleGymGroups(entries, today = today).map { it.name })
    }

    @Test
    fun `excluded names are dropped`() {
        val entries = listOf(entry("Chest"), entry("Back"), entry("Legs"))
        val eligible = WorkoutEligibility.eligibleGymGroups(entries, excluded = setOf("Chest"), today = today)
        assertEquals(listOf("Back", "Legs"), eligible.map { it.name })
    }

    // MARK: - Today's groups (on-device)

    private fun todaysGroups(vararg entries: MuscleEntry) =
        WorkoutEligibility.groupsForToday(entries.toList(), today).map { it.name }

    @Test
    fun `the most rested group's day is chosen`() = assertEquals(
        listOf("Legs", "Abs"),
        todaysGroups(entry("Chest", 3), entry("Back", 4), entry("Triceps", 3), entry("Legs", 9), entry("Abs", 9)),
    )

    @Test
    fun `a day with one group is skipped`() = assertEquals(
        listOf("Espalda", "Bíceps"),
        todaysGroups(entry("Pecho", 12), entry("Espalda", 5), entry("Bíceps", 5), entry("Piernas", 3)),
    )

    @Test
    fun `without a full day every group comes back most rested first`() = assertEquals(
        listOf("Upper body", "Legs", "Chest"),
        todaysGroups(entry("Chest", 2), entry("Upper body"), entry("Legs", 5)),
    )

    // MARK: - Echoed names

    @Test
    fun `echoed name tolerates case, accents and trailing noise`() {
        val names = listOf("Piernas", "Bíceps")
        assertTrue(WorkoutEligibility.echoedNameMatches("biceps", 1, names))
        assertTrue(WorkoutEligibility.echoedNameMatches("Piernas: piernas/abdomen", 0, names))
        assertFalse(WorkoutEligibility.echoedNameMatches("Piernas", 1, names))
        assertFalse(WorkoutEligibility.echoedNameMatches("Piernas", 7, names))
    }

    @Test
    fun `echoed name must not be a better match for another group`() {
        val names = listOf("Chest", "Chest & triceps")
        assertFalse(WorkoutEligibility.echoedNameMatches("Chest & triceps", 0, names))
        assertTrue(WorkoutEligibility.echoedNameMatches("Chest & triceps", 1, names))
        assertFalse(WorkoutEligibility.echoedNameMatches("Arms", 0, listOf("Arm")))
    }

    // MARK: - Resolving answers

    private val eligible = listOf(entry("Chest"), entry("Shoulders"), entry("Back"))

    private fun answer(vararg blocks: CoachAnswer.Block) = CoachAnswer(blocks.toList(), "Push", "Push day.")

    @Test
    fun `a valid answer resolves to two blocks with three exercises at most`() {
        val result = answer(
            CoachAnswer.Block(0, "Chest", listOf("Bench", "Fly", "Dips", "Extra")),
            CoachAnswer.Block(1, "Shoulders", listOf("Press", "Raise", "Face pull")),
        ).resolve(eligible)
        assertEquals(listOf("Chest", "Shoulders"), result.blocks.map { it.groupName })
        assertEquals(3, result.blocks[0].exercises.size)
    }

    @Test(expected = InvalidCoachAnswerException::class)
    fun `a name that disagrees with its index leaves one group and is rejected`() {
        answer(
            CoachAnswer.Block(0, "Chest", listOf("Bench")),
            CoachAnswer.Block(1, "Back", listOf("Row")),
        ).resolve(eligible)
    }

    @Test(expected = InvalidCoachAnswerException::class)
    fun `the same group twice is rejected`() {
        answer(
            CoachAnswer.Block(0, "Chest", listOf("Bench")),
            CoachAnswer.Block(0, "Chest", listOf("Fly")),
        ).resolve(eligible)
    }

    @Test
    fun `json from the schema parses`() {
        val json = """{"blocks":[{"groupIndex":0,"groupName":"Chest","exercises":["Bench","Fly","Dips"]},
            {"groupIndex":1,"groupName":"Shoulders","exercises":["Press","Raise","Face pull"]}],
            "focus":"Push","rationale":"Push day."}"""
        val parsed = CoachAnswerJson.parse(json)
        assertEquals(1, parsed.blocks[1].groupIndex)
        assertEquals("Push", parsed.resolve(eligible).focus)
    }

    @Test(expected = InvalidCoachAnswerException::class)
    fun `malformed json is an invalid answer`() {
        CoachAnswerJson.parse("Sure! Here is your day: chest and shoulders")
    }

    @Test
    fun `json inside a code fence parses`() {
        val json = """{"blocks":[{"groupIndex":0,"groupName":"Chest","exercises":["Bench"]}],"focus":"Push","rationale":"Why"}"""
        assertEquals("Push", CoachAnswerJson.parse("```json\n$json\n```").focus)
    }

    // MARK: - History and prompt

    @Test
    fun `the on-device prompt has the short rules, the json and the groups`() {
        val prompt = CoachPrompts.onDevicePrompt(listOf("Pecho", "Hombros"), "es")
        assertTrue(prompt, prompt.contains("0=Pecho, 1=Hombros"))
        assertTrue(prompt, prompt.contains("\"groupIndex\""))
        assertTrue(prompt, prompt.contains("Para CADA grupo"))
        assertFalse(prompt, prompt.contains("historial"))
        assertFalse(prompt, prompt.contains("La justificación es UNA"))
        assertTrue(prompt, prompt.endsWith("focus, ejercicios y justificación."))
    }

    @Test
    fun `both Spanish prompts ask for muscles instead of push and pull`() {
        val rule = "nunca escribas las palabras empuje ni tirón"
        assertTrue(CoachPrompts.instructions("es").contains(rule))
        assertTrue(CoachPrompts.onDevicePrompt(listOf("Pecho", "Hombros"), "es").contains(rule))
        assertFalse(CoachPrompts.instructions("es").contains("hoy toca tirón"))
    }

    @Test
    fun `history lines follow the list order and the 4-week window`() {
        val lines = CoachHistory.lines(listOf(entry("Chest", 1, 8, 40), entry("Back")), today)
        assertEquals(CoachHistory.Line(0, "Chest", 1, 2), lines[0])
        assertEquals(CoachHistory.Line(1, "Back", null, 0), lines[1])
    }

    @Test
    fun `the prompt numbers groups and is written in the app language`() {
        val lines = CoachHistory.lines(listOf(entry("Pecho", 1), entry("Espalda")), today)
        val prompt = CoachPrompts.prompt(lines, "es")
        assertTrue(prompt, prompt.contains("0=Pecho: ayer; 1"))
        assertTrue(prompt, prompt.contains("1=Espalda: no en las últimas 4 semanas; 0"))
        assertTrue(CoachPrompts.instructions("es").endsWith("Respondé en español."))
        assertTrue(CoachPrompts.instructions("de").endsWith("Answer in English."))
    }

    // MARK: - Coach rules

    private class FakeSuggester(var next: (List<MuscleEntry>) -> RoutineSuggestion) : RoutineSuggester {
        val calls = mutableListOf<List<String>>()
        override suspend fun suggest(eligible: List<MuscleEntry>, language: String): CoachResult {
            calls += eligible.map { it.name }
            return CoachResult(next(eligible), CoachEngine.GEMINI)
        }
    }

    private class SpyAnalytics : AnalyticsTracker {
        val events = mutableListOf<AnalyticsEvent>()
        override fun track(event: AnalyticsEvent) { events += event }
    }

    private fun day(vararg groups: String) =
        RoutineSuggestion("Day", groups.map { RoutineSuggestion.Block(it, listOf("x")) }, "Why")

    @Test
    fun `another excludes the previous groups and tracks each generation`() = runTest {
        val entries = listOf(entry("Chest"), entry("Shoulders"), entry("Back"), entry("Biceps"))
        val fake = FakeSuggester { day(it[0].name, it[1].name) }
        val analytics = SpyAnalytics()
        val coach = RoutineCoach(fake, analytics) { today }

        coach.generate(entries, "en", regenerate = false)
        coach.generate(entries, "en", regenerate = true)

        assertEquals(listOf("Back", "Biceps"), fake.calls[1])
        assertEquals(listOf("Back", "Biceps"), coach.state.value.suggestion!!.blocks.map { it.groupName })
        assertEquals(listOf("coach_generated", "coach_generated"), analytics.events.map { it.name })
        assertEquals("gemini", analytics.events[0].parameters["engine"])
    }

    @Test
    fun `another with nothing else to offer keeps the day and says so`() = runTest {
        val entries = listOf(entry("Chest"), entry("Shoulders"))
        val fake = FakeSuggester { day("Chest", "Shoulders") }
        val coach = RoutineCoach(fake, SpyAnalytics()) { today }

        coach.generate(entries, "en", regenerate = false)
        coach.generate(entries, "en", regenerate = true)

        assertEquals(1, fake.calls.size)
        assertTrue(coach.state.value.noOtherOption)
        assertEquals(listOf("Chest", "Shoulders"), coach.state.value.suggestion!!.blocks.map { it.groupName })
    }

    @Test
    fun `a failure keeps the previous suggestion and tracks nothing`() = runTest {
        val entries = listOf(entry("Chest"), entry("Shoulders"), entry("Back"), entry("Biceps"))
        val fake = FakeSuggester { day("Chest", "Shoulders") }
        val analytics = SpyAnalytics()
        val coach = RoutineCoach(fake, analytics) { today }

        coach.generate(entries, "en", regenerate = false)
        fake.next = { throw InvalidCoachAnswerException("bad") }
        coach.generate(entries, "en", regenerate = true)

        val state = coach.state.value
        assertTrue(state.failed)
        assertFalse(state.isGenerating)
        assertEquals(listOf("Chest", "Shoulders"), state.suggestion!!.blocks.map { it.groupName })
        assertEquals(1, analytics.events.size)
    }

    @Test
    fun `fewer than two gym groups fails without calling the model`() = runTest {
        val fake = FakeSuggester { day("Chest", "Back") }
        val coach = RoutineCoach(fake, SpyAnalytics()) { today }

        coach.generate(listOf(entry("Chest"), entry("Yoga", category = "yoga")), "en", regenerate = false)

        assertTrue(fake.calls.isEmpty())
        assertTrue(coach.state.value.failed)
        assertNull(coach.state.value.suggestion)
    }
}
