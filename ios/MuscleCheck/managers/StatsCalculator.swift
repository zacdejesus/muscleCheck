//
//  StatsCalculator.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 21/04/2026.
//

import Foundation

/// Stateless struct with pure functions for computing training statistics.
struct StatsCalculator {

    // MARK: - Muscle Frequency

    /// Returns total unique training days per muscle, sorted by count descending.
    /// - Parameter interval: only sessions in `[start, end)` count; nil = all time.
    static func frequencyByMuscle(
        from entries: [MuscleEntry],
        in interval: DateInterval? = nil
    ) -> [(muscle: String, count: Int)] {
        let calendar = Date.appCalendar
        return entries
            .map { entry in
                var uniqueDays: Set<Date> = []
                for session in entry.sessions {
                    if let interval, session.date < interval.start || session.date >= interval.end { continue }
                    uniqueDays.insert(calendar.startOfDay(for: session.date))
                }
                return (muscle: entry.name, count: uniqueDays.count)
            }
            .filter { $0.count > 0 }
            .sorted { $0.count > $1.count }
    }

    // MARK: - Summary Stats

    /// Total unique days trained across all history.
    static func totalDaysTrained(from entries: [MuscleEntry]) -> Int {
        StreakCalculator.uniqueTrainingDays(from: entries).count
    }

    /// Average unique training days per week over the last `numberOfWeeks` calendar weeks,
    /// the current one included (it counts as a full week, so the figure ramps up as it fills).
    static func averageTrainingDaysPerWeek(
        from entries: [MuscleEntry],
        numberOfWeeks: Int = 8,
        now: Date = Date()
    ) -> Double {
        let calendar = Date.appCalendar
        guard numberOfWeeks > 0,
              let currentWeekStart = calendar.startOfDay(for: now).startOfWeek(using: calendar),
              let windowStart = calendar.date(byAdding: .weekOfYear, value: -(numberOfWeeks - 1), to: currentWeekStart),
              let windowEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: currentWeekStart)
        else { return 0 }

        let daysInWindow = StreakCalculator.uniqueTrainingDays(from: entries)
            .filter { $0 >= windowStart && $0 < windowEnd }
            .count
        return Double(daysInWindow) / Double(numberOfWeeks)
    }
}
