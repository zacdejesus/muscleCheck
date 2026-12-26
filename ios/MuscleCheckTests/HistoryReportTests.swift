//
//  HistoryReportTests.swift
//  MuscleCheckTests
//
//  The numbers the History PDF prints for a picked range, its pagination, and the file
//  the renderer writes.
//

import Testing
import Foundation
import CoreGraphics
@testable import MuscleCheck

struct HistoryReportTests {

    private func makeEntry(name: String, dates: [Date]) -> MuscleEntry {
        let entry = MuscleEntry(name: name)
        for date in dates { entry.addSession(date) }
        return entry
    }

    /// Noon, so no time zone shift moves the day. 2026-06-08 is a Monday.
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Date.appCalendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private var sample: [MuscleEntry] {
        [
            makeEntry(name: "Pecho", dates: [date(2026, 6, 1), date(2026, 6, 8), date(2026, 6, 10)]),
            makeEntry(name: "Espalda", dates: [date(2026, 6, 10), date(2026, 6, 20)])
        ]
    }

    // MARK: - Totals

    @Test
    func countsOnlyTheDaysInsideTheRange() {
        let report = HistoryReport(entries: sample, from: date(2026, 6, 8), through: date(2026, 6, 14))

        #expect(report.daysTrained == 2)
        #expect(report.weekCount == 1)
        #expect(report.averageDaysPerWeek == 2)
        #expect(report.muscleFrequency.map(\.muscle) == ["Pecho", "Espalda"])
        #expect(report.muscleFrequency.map(\.count) == [2, 1])
        #expect(report.weeks == [HistoryReport.Week(
            start: Date.appCalendar.startOfDay(for: date(2026, 6, 8)), daysTrained: 2, groups: ["Pecho", "Espalda"]
        )])
    }

    @Test
    func bothEndsAreIncludedAndTheirOrderDoesNotMatter() {
        let report = HistoryReport(entries: sample, from: date(2026, 6, 20), through: date(2026, 6, 10))

        #expect(report.firstDay == Date.appCalendar.startOfDay(for: date(2026, 6, 10)))
        #expect(report.lastDay == Date.appCalendar.startOfDay(for: date(2026, 6, 20)))
        #expect(report.dayCount == 11)
        #expect(report.daysTrained == 2)
    }

    @Test
    func weeksCutByTheRangeCountOnlyTheirDaysInRange() {
        // Wednesday to the next Tuesday touches two calendar weeks.
        let report = HistoryReport(entries: sample, from: date(2026, 6, 10), through: date(2026, 6, 16))

        #expect(report.weekCount == 2)
        #expect(report.weeks.map(\.start) == [date(2026, 6, 8), date(2026, 6, 15)].map(Date.appCalendar.startOfDay))
        // June 8 is before the range, so the first week only has June 10.
        #expect(report.weeks.map(\.daysTrained) == [1, 0])
        #expect(report.weeks[1].groups.isEmpty)
        #expect(report.averageDaysPerWeek == 0.5)
    }

    @Test
    func aRangeWithNothingLoggedIsOneOverviewPage() {
        let report = HistoryReport(entries: sample, from: date(2026, 7, 1), through: date(2026, 7, 31))

        #expect(!report.hasTrainingData)
        #expect(report.muscleFrequency.isEmpty)
        #expect(HistoryReportLayout.pages(for: report) == [.overview])
    }

    // MARK: - Presets

    @Test
    func theDefaultRangeIsTheLastFourWeeksIncludingToday() {
        let range = HistoryReport.defaultRange(now: date(2026, 6, 28))
        #expect(range.from == Date.appCalendar.startOfDay(for: date(2026, 6, 1)))
        #expect(range.through == Date.appCalendar.startOfDay(for: date(2026, 6, 28)))
    }

    @Test
    func allTimeStartsOnTheFirstLoggedDay() {
        #expect(HistoryReport.firstTrainingDay(in: sample) == Date.appCalendar.startOfDay(for: date(2026, 6, 1)))
        #expect(HistoryReport.firstTrainingDay(in: [MuscleEntry(name: "Pecho")]) == nil)
    }

    // MARK: - Pagination and file

    @Test
    func longRangesSpillTheWeekTableOverSeveralPages() {
        let chest = makeEntry(name: "Pecho", dates: [date(2026, 1, 5)])
        // Jan 5 to Oct 4, 2026: 39 calendar weeks.
        let report = HistoryReport(entries: [chest], from: date(2026, 1, 5), through: date(2026, 10, 4))
        #expect(report.weekCount == 39)

        let pages = HistoryReportLayout.pages(for: report)
        #expect(pages == [.overview, .weeks(0 ..< 16), .weeks(16 ..< 32), .weeks(32 ..< 39)])
    }

    @MainActor
    @Test
    func theRendererWritesOnePDFPagePerLayoutPage() throws {
        let report = HistoryReport(entries: sample, from: date(2026, 1, 5), through: date(2026, 10, 4))
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = try HistoryPDFRenderer.render(report, generatedOn: date(2026, 10, 5), in: directory)

        #expect(url.lastPathComponent == "MuscleCheck-2026-01-05_2026-10-04.pdf")
        let pdf = try #require(CGPDFDocument(url as CFURL))
        #expect(pdf.numberOfPages == HistoryReportLayout.pages(for: report).count)
        let box = try #require(pdf.page(at: 1)).getBoxRect(.mediaBox)
        #expect(box.size == HistoryReportLayout.pageSize)
    }

    @Test
    func theExportEventSendsTheRangeLength() {
        let event = AnalyticsEvent.historyExported(rangeDays: 28)
        #expect(event.name == "history_exported")
        #expect(event.parameters["range_days"] as? Int == 28)
    }
}
