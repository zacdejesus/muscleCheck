//
//  StatsCalculatorTests.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 21/04/2026.
//

import Testing
@testable import MuscleCheck
import Foundation

struct StatsCalculatorTests {

    // MARK: - Helpers

    private func makeEntry(name: String, daysAgo: [Int]) -> MuscleEntry {
        let entry = MuscleEntry(name: name)
        let calendar = Date.appCalendar
        for day in daysAgo {
            if let date = calendar.date(byAdding: .day, value: -day, to: Date()) {
                entry.addSession(date)
            }
        }
        return entry
    }

    // MARK: - totalDaysTrained

    @Test
    func testTotalDaysTrainedNoEntries() {
        #expect(StatsCalculator.totalDaysTrained(from: []) == 0)
    }

    @Test
    func testTotalDaysTrainedDeduplicatesAcrossEntries() {
        // Two entries trained on same day → should count as 1
        let entry1 = makeEntry(name: "Pecho", daysAgo: [0, 1])
        let entry2 = makeEntry(name: "Espalda", daysAgo: [0, 2])
        // Unique days: today (0), yesterday (1), 2 days ago (2) = 3
        #expect(StatsCalculator.totalDaysTrained(from: [entry1, entry2]) == 3)
    }

    // MARK: - frequencyByMuscle

    @Test
    func testFrequencyByMuscleEmpty() {
        #expect(StatsCalculator.frequencyByMuscle(from: []).isEmpty)
    }

    @Test
    func testFrequencyByMuscleExcludesZeroCount() {
        let entry = MuscleEntry(name: "Sin actividad") // no sessions
        #expect(StatsCalculator.frequencyByMuscle(from: [entry]).isEmpty)
    }

    @Test
    func testFrequencyByMuscleSortedDescending() {
        let entry1 = makeEntry(name: "Pecho", daysAgo: [0, 1, 2])    // 3 days
        let entry2 = makeEntry(name: "Espalda", daysAgo: [0, 1])      // 2 days
        let entry3 = makeEntry(name: "Piernas", daysAgo: [0, 1, 2, 3]) // 4 days

        let result = StatsCalculator.frequencyByMuscle(from: [entry1, entry2, entry3])

        #expect(result[0].muscle == "Piernas")
        #expect(result[0].count == 4)
        #expect(result[1].muscle == "Pecho")
        #expect(result[1].count == 3)
        #expect(result[2].muscle == "Espalda")
        #expect(result[2].count == 2)
    }

    @Test
    func testFrequencyByMuscleDeduplicatesSameDayDates() {
        // Adding the same day twice should count as 1 (addSession guards duplicates)
        let entry = makeEntry(name: "Pecho", daysAgo: [0, 0])
        let result = StatsCalculator.frequencyByMuscle(from: [entry])
        #expect(result.first?.count == 1)
    }

    // MARK: - averageTrainingDaysPerWeek

    /// Sunday 2026-03-08, the last day of the week starting Monday 2026-03-02.
    private let sunday = Date.appCalendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12))!

    private func makeEntry(name: String, daysBefore now: Date, _ offsets: [Int]) -> MuscleEntry {
        let entry = MuscleEntry(name: name)
        for offset in offsets {
            entry.addSession(Date.appCalendar.date(byAdding: .day, value: -offset, to: now)!)
        }
        return entry
    }

    @Test
    func testAverageReturnsZeroForNoEntries() {
        let avg = StatsCalculator.averageTrainingDaysPerWeek(from: [], numberOfWeeks: 4, now: sunday)
        #expect(avg == 0.0)
    }

    @Test
    func testAverageIsCorrect() {
        // One day this week → 1 day / 4 weeks.
        let entry = makeEntry(name: "Pecho", daysBefore: sunday, [0])
        let avg = StatsCalculator.averageTrainingDaysPerWeek(from: [entry], numberOfWeeks: 4, now: sunday)
        #expect(avg == 0.25)
    }

    @Test
    func testAverageCountsSharedDaysOnce() {
        // Chest and back on the same two days are two training days, not four.
        let chest = makeEntry(name: "Pecho", daysBefore: sunday, [0, 2])
        let back = makeEntry(name: "Espalda", daysBefore: sunday, [0, 2])
        let avg = StatsCalculator.averageTrainingDaysPerWeek(from: [chest, back], numberOfWeeks: 2, now: sunday)
        #expect(avg == 1.0)
    }

    @Test
    func testAverageWindowStartsOnTheMondayOfTheOldestWeek() {
        // 2-week window from a Sunday: Monday 13 days back is in, Sunday 14 days back is out.
        let entry = makeEntry(name: "Pecho", daysBefore: sunday, [13, 14])
        let avg = StatsCalculator.averageTrainingDaysPerWeek(from: [entry], numberOfWeeks: 2, now: sunday)
        #expect(avg == 0.5)
    }

    @Test
    func testAverageIgnoresFutureWeeks() {
        let entry = makeEntry(name: "Pecho", daysBefore: sunday, [-1])
        let avg = StatsCalculator.averageTrainingDaysPerWeek(from: [entry], numberOfWeeks: 4, now: sunday)
        #expect(avg == 0.0)
    }
}
