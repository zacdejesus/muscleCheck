package com.zadkiel.musclecheck.domain

import com.zadkiel.musclecheck.domain.model.MuscleEntry
import com.zadkiel.musclecheck.domain.model.WorkoutSession
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate

/** The numbers the History PDF prints for a picked range, and its pagination. Mirrors iOS `HistoryReportTests`. */
class HistoryReportTest {

    private var sessionId = 0

    private fun entry(name: String, vararg dates: LocalDate) = MuscleEntry(
        id = name,
        name = name,
        isChecked = false,
        weekOfYear = 1,
        year = 2026,
        dateCreated = Instant.EPOCH,
        category = "gym",
        icon = "figure.strengthtraining.traditional",
        sessions = dates.map { WorkoutSession(id = "s${sessionId++}", date = it) },
    )

    /** 2026-06-08 is a Monday. */
    private fun day(m: Int, d: Int) = LocalDate.of(2026, m, d)

    private val sample get() = listOf(
        entry("Pecho", day(6, 1), day(6, 8), day(6, 10)),
        entry("Espalda", day(6, 10), day(6, 20)),
    )

    @Test
    fun `counts only the days inside the range`() {
        val report = HistoryReport(sample, day(6, 8), day(6, 14))
        assertEquals(2, report.daysTrained)
        assertEquals(1, report.weekCount)
        assertEquals(2.0, report.averageDaysPerWeek, 1e-9)
        assertEquals(listOf("Pecho" to 2, "Espalda" to 1), report.muscleFrequency.map { it.muscle to it.count })
        assertEquals(listOf(HistoryReport.Week(day(6, 8), 2, listOf("Pecho", "Espalda"))), report.weeks)
    }

    @Test
    fun `both ends are included and their order does not matter`() {
        val report = HistoryReport(sample, day(6, 20), day(6, 10))
        assertEquals(day(6, 10), report.firstDay)
        assertEquals(day(6, 20), report.lastDay)
        assertEquals(11, report.dayCount)
        assertEquals(2, report.daysTrained)
    }

    @Test
    fun `weeks cut by the range count only their days in range`() {
        // Wednesday to the next Tuesday touches two calendar weeks.
        val report = HistoryReport(sample, day(6, 10), day(6, 16))
        assertEquals(listOf(day(6, 8), day(6, 15)), report.weeks.map { it.start })
        // June 8 is before the range, so the first week only has June 10.
        assertEquals(listOf(1, 0), report.weeks.map { it.daysTrained })
        assertTrue(report.weeks[1].groups.isEmpty())
        assertEquals(0.5, report.averageDaysPerWeek, 1e-9)
    }

    @Test
    fun `a range with nothing logged is one overview page`() {
        val report = HistoryReport(sample, day(7, 1), day(7, 31))
        assertFalse(report.hasTrainingData)
        assertTrue(report.muscleFrequency.isEmpty())
        assertEquals(listOf(HistoryReportPage.Overview), HistoryReportPage.pagesFor(report))
    }

    @Test
    fun `presets start four weeks back and on the first logged day`() {
        assertEquals(day(6, 1)..day(6, 28), HistoryReport.defaultRange(day(6, 28)))
        assertEquals(day(6, 1), HistoryReport.firstTrainingDay(sample))
        assertNull(HistoryReport.firstTrainingDay(listOf(entry("Pecho"))))
    }

    @Test
    fun `long ranges spill the week table over several pages`() {
        // Jan 5 to Oct 4, 2026: 39 calendar weeks.
        val report = HistoryReport(listOf(entry("Pecho", day(1, 5))), day(1, 5), day(10, 4))
        assertEquals(39, report.weekCount)
        assertEquals(
            listOf(
                HistoryReportPage.Overview,
                HistoryReportPage.Weeks(0 until 16),
                HistoryReportPage.Weeks(16 until 32),
                HistoryReportPage.Weeks(32 until 39),
            ),
            HistoryReportPage.pagesFor(report),
        )
    }
}
