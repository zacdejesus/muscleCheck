//
//  HistoryReport.swift
//  MuscleCheck
//
//  What the History PDF shows for a user-picked range of days. Pure data, built from the
//  entries, so the numbers are tested without rendering anything.
//

import Foundation

struct HistoryReport {

    /// One calendar week (Monday first) that overlaps the range.
    struct Week: Equatable {
        let start: Date
        /// Distinct days trained inside the range, so a week cut by the range's edge
        /// only counts its days in range.
        let daysTrained: Int
        /// Groups trained that week, most days first, then by name.
        let groups: [String]
    }

    /// First day of the range, at the start of the day.
    let firstDay: Date
    /// Last day of the range, at the start of the day. Inclusive.
    let lastDay: Date
    let daysTrained: Int
    /// Calendar weeks the range touches, partial ones included.
    let weekCount: Int
    let averageDaysPerWeek: Double
    let muscleFrequency: [(muscle: String, count: Int)]
    /// Oldest first.
    let weeks: [Week]

    /// Number of days the range covers, both ends included.
    var dayCount: Int {
        (Date.appCalendar.dateComponents([.day], from: firstDay, to: lastDay).day ?? 0) + 1
    }

    var hasTrainingData: Bool { daysTrained > 0 }

    /// - Parameters:
    ///   - from, through: any time on the first and last day; the order doesn't matter.
    init(entries: [MuscleEntry], from: Date, through: Date) {
        let calendar = Date.appCalendar
        let first = calendar.startOfDay(for: min(from, through))
        let last = calendar.startOfDay(for: max(from, through))
        firstDay = first
        lastDay = last

        let end = calendar.date(byAdding: .day, value: 1, to: last) ?? last
        let interval = DateInterval(start: first, end: end)

        // Day → groups trained that day, only inside the range.
        var groupsByDay: [Date: Set<String>] = [:]
        for entry in entries {
            for session in entry.sessions where session.date >= first && session.date < end {
                groupsByDay[calendar.startOfDay(for: session.date), default: []].insert(entry.name)
            }
        }
        daysTrained = groupsByDay.count
        muscleFrequency = StatsCalculator.frequencyByMuscle(from: entries, in: interval)

        var weeks: [Week] = []
        var weekStart = first.startOfWeek(using: calendar) ?? first
        while weekStart <= last {
            let next = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) ?? end
            let days = groupsByDay.filter { $0.key >= weekStart && $0.key < next }
            var dayCountByGroup: [String: Int] = [:]
            for groups in days.values {
                for group in groups { dayCountByGroup[group, default: 0] += 1 }
            }
            let groups = dayCountByGroup
                .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
                .map(\.key)
            weeks.append(Week(start: weekStart, daysTrained: days.count, groups: groups))
            weekStart = next
        }
        self.weeks = weeks
        weekCount = weeks.count
        averageDaysPerWeek = weeks.isEmpty ? 0 : Double(daysTrained) / Double(weeks.count)
    }

    /// The range a fresh export starts on: the last four weeks, today included.
    static func defaultRange(now: Date = Date()) -> (from: Date, through: Date) {
        let calendar = Date.appCalendar
        let today = calendar.startOfDay(for: now)
        return (calendar.date(byAdding: .day, value: -27, to: today) ?? today, today)
    }

    /// The first day anything was logged, for the "All time" preset.
    static func firstTrainingDay(in entries: [MuscleEntry]) -> Date? {
        entries.flatMap { $0.sessions.map(\.date) }.min().map { Date.appCalendar.startOfDay(for: $0) }
    }
}
