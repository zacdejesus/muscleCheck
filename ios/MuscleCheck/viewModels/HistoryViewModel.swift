//
//  HistoryViewModel.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 07/06/2025.
//


import Foundation
import SwiftData

final class HistoryViewModel: ObservableObject {

    /// The day whose week is highlighted and whose breakdown is shown below the calendar.
    @Published var selectedDate: Date
    /// The month currently rendered in the grid (changed by the chevrons).
    @Published var displayedMonth: Date
    /// Calendar starts collapsed to the selected week; tapping the header expands it to the full month.
    @Published var isCalendarExpanded: Bool = false
    @Published var entries: [MuscleEntry]
    /// Today, injectable so tests and snapshots don't depend on the day they run.
    private let now: () -> Date

    init(entries: [MuscleEntry], now: @escaping () -> Date = Date.init) {
        self.entries = entries
        self.now = now
        let today = now()
        selectedDate = today
        displayedMonth = today
    }

    static func create(with entries: [MuscleEntry], now: @escaping () -> Date = Date.init) -> HistoryViewModel {
        return HistoryViewModel(entries: entries, now: now)
    }

    // MARK: - Summary (all-time, independent of the month on screen)

    /// Computed once per change in the data, not on every body pass: day taps, chevrons and
    /// the expand animation re-render History without touching the entries.
    ///
    /// The cache is keyed on a cheap signature instead of being refreshed from
    /// `onChange(of: entries)`. Checking a group only mutates an existing model, so the
    /// `@Query` array stays equal and `onChange` never fires (the side panel froze that way
    /// before). Building the signature reads every entry's sessions inside the body, which
    /// keeps SwiftData's observation live, and a changed signature recomputes the summary.
    var summary: HistorySummary {
        let key = summarySignature()
        if let cached = cachedSummary, cached.key == key { return cached.summary }
        let fresh = HistorySummary(entries: entries, now: now())
        cachedSummary = (key, fresh)
        return fresh
    }

    private var cachedSummary: (key: Int, summary: HistorySummary)?

    /// Changes when a session is added or removed, a group is renamed, or the day rolls
    /// over (the 8-week average depends on today). O(entries + sessions).
    private func summarySignature() -> Int {
        var hasher = Hasher()
        hasher.combine(Date.appCalendar.startOfDay(for: now()))
        for entry in entries {
            hasher.combine(entry.name)
            hasher.combine(entry.sessions.count)
            hasher.combine(entry.sessions.map(\.date).max())
        }
        return hasher.finalize()
    }

    // MARK: - Calendar grid (delegates to MonthCalendarCalculator)

    var weeks: [[CalendarDay]] {
        MonthCalendarCalculator.monthMatrix(for: displayedMonth)
    }

    var intensityByDay: [Date: Int] {
        MonthCalendarCalculator.muscleCountByDay(from: entries)
    }

    var monthTrainedCount: Int {
        MonthCalendarCalculator.trainedDayCount(inMonthOf: displayedMonth, from: entries)
    }

    var weekBreakdown: [DayActivities] {
        MonthCalendarCalculator.weekBreakdown(forWeekContaining: selectedDate, from: entries, through: now())
    }

    /// The single Monday-first week shown when the calendar is collapsed.
    var selectedWeek: [CalendarDay] {
        MonthCalendarCalculator.weekRow(forWeekContaining: selectedDate)
    }

    /// "Junio 2026" — capitalized for the header.
    var monthTitle: String {
        Self.monthTitleFormatter.string(from: displayedMonth).sentenceCased()
    }

    /// "junio" — lowercase, used mid-sentence in the month summary caption.
    var monthName: String {
        Self.monthNameFormatter.string(from: displayedMonth)
    }

    // MARK: - Navigation

    func goToPreviousMonth() {
        if let prev = Date.appCalendar.date(byAdding: .month, value: -1, to: displayedMonth) {
            displayedMonth = prev
        }
    }

    func goToNextMonth() {
        if let next = Date.appCalendar.date(byAdding: .month, value: 1, to: displayedMonth) {
            displayedMonth = next
        }
    }

    func select(_ day: Date) {
        selectedDate = day
        // Tapping a leading/trailing day follows it into its month (Calendar.app behavior).
        if !Date.appCalendar.isDate(day, equalTo: displayedMonth, toGranularity: .month) {
            displayedMonth = day
        }
        // Picking a day collapses back to its week (Calendar.app behavior).
        isCalendarExpanded = false
    }

    func goToPreviousWeek() { shiftSelectedWeek(by: -1) }
    func goToNextWeek() { shiftSelectedWeek(by: 1) }

    /// Moves the collapsed view a week at a time, keeping `displayedMonth` (and the header
    /// label) in step with the visible week.
    private func shiftSelectedWeek(by value: Int) {
        guard let next = Date.appCalendar.date(byAdding: .weekOfYear, value: value, to: selectedDate) else { return }
        selectedDate = next
        displayedMonth = next
    }

    func toggleCalendarExpanded() {
        isCalendarExpanded.toggle()
        // Expanding shows the month around the selected day.
        if isCalendarExpanded { displayedMonth = selectedDate }
    }

    // MARK: - Formatters

    private static let monthTitleFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("LLLL yyyy")
        return f
    }()

    private static let monthNameFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("LLLL")
        return f
    }()
}

/// What History's summary cards and "What you train most" show, all time.
struct HistorySummary {
    let totalDaysTrained: Int
    /// Over the last 8 weeks, current one included.
    let averageDaysPerWeek: Double
    let muscleFrequency: [(muscle: String, count: Int)]

    /// Whether anything was ever logged; the summary and "What you train most" hide until then.
    var hasTrainingData: Bool { totalDaysTrained > 0 }

    init(entries: [MuscleEntry], now: Date) {
        totalDaysTrained = StatsCalculator.totalDaysTrained(from: entries)
        averageDaysPerWeek = StatsCalculator.averageTrainingDaysPerWeek(from: entries, now: now)
        muscleFrequency = StatsCalculator.frequencyByMuscle(from: entries)
    }
}
