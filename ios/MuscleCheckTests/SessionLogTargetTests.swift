//
//  SessionLogTargetTests.swift
//  MuscleCheckTests
//
//  What the session log opens with (#69): the prefill, the "Last time" line, the last
//  trained date and the progress points, for any day the log is opened on (today or a
//  past day from History).
//

import Testing
import Foundation
@testable import MuscleCheck

struct SessionLogTargetTests {

    private func date(_ day: Int, hour: Int = 12) -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 3; c.day = day; c.hour = hour
        return Date.appCalendar.date(from: c)!
    }

    private func target(_ sessions: [WorkoutSession], on day: Int, metric: MetricType = .strength, limit: Int = 8) -> SessionLogTarget {
        SessionLogTarget(title: "Press", metric: metric, sessions: sessions, date: date(day), progressLimit: limit)
    }

    // MARK: - Prefill and "Last time"

    @Test
    func prefillIsThatDaysSessionWhenThereIsOne() {
        let sameDay = WorkoutSession(weight: 40, date: date(10, hour: 18))
        let t = target([WorkoutSession(weight: 35, date: date(3)), sameDay], on: 10)
        #expect(t.prefill == sameDay)
    }

    @Test
    func prefillFallsBackToTheLatestSessionBefore() {
        let before = WorkoutSession(weight: 35, date: date(3))
        let t = target([WorkoutSession(weight: 30, date: date(1)), before], on: 10)
        #expect(t.prefill == before)
    }

    @Test
    func previousSkipsTheSameDayAndSessionsWithoutAValue() {
        let withValue = WorkoutSession(weight: 35, date: date(3))
        let checkOnly = WorkoutSession(date: date(6))
        let sameDay = WorkoutSession(weight: 40, date: date(10))
        let t = target([withValue, checkOnly, sameDay], on: 10)
        #expect(t.previous == withValue)
    }

    @Test
    func sessionsAfterTheDayAreIgnored() {
        // Opening a past day from History must not prefill from a later session.
        let past = WorkoutSession(weight: 35, date: date(3))
        let future = WorkoutSession(weight: 50, date: date(20))
        let t = target([past, future], on: 10)
        #expect(t.prefill == past)
        #expect(t.previous == past)
        #expect(t.lastTrained == past.date)
        #expect(t.progress.map(\.value) == [35])
    }

    @Test
    func noSessionsMeansNothingToShow() {
        let t = target([], on: 10)
        #expect(t.prefill == nil)
        #expect(t.previous == nil)
        #expect(t.lastTrained == nil)
        #expect(t.progress.isEmpty)
    }

    @Test
    func lastTrainedCountsACheckWithoutAValue() {
        let check = WorkoutSession(date: date(8))
        let t = target([WorkoutSession(weight: 35, date: date(3)), check], on: 10)
        #expect(t.lastTrained == check.date)
    }

    // MARK: - Progress

    @Test
    func progressIsOldestFirstWhateverTheInputOrder() {
        let sessions = [
            WorkoutSession(weight: 37.5, date: date(9)),
            WorkoutSession(weight: 30, date: date(1)),
            WorkoutSession(weight: 35, date: date(5)),
        ]
        #expect(target(sessions, on: 10).progress.map(\.value) == [30, 35, 37.5])
    }

    @Test
    func progressKeepsOnlyTheLastPoints() {
        let sessions = (1...10).map { WorkoutSession(weight: Double($0), date: date($0)) }
        #expect(target(sessions, on: 10, limit: 3).progress.map(\.value) == [8, 9, 10])
    }

    @Test
    func progressSkipsSessionsWithoutTheMainValue() {
        let sessions = [
            WorkoutSession(weight: 30, date: date(1)),
            WorkoutSession(sets: 3, reps: 8, date: date(2)),
            WorkoutSession(weight: 32.5, date: date(3)),
        ]
        #expect(target(sessions, on: 10).progress.map(\.value) == [30, 32.5])
    }

    // MARK: - Main value per metric

    @Test
    func mainValueUsesTheMetricsUnit() {
        let s = WorkoutSession(weight: 40, durationSeconds: 1_800, distanceMeters: 5_000, date: date(1))
        #expect(SessionLogTarget.mainValue(of: s, metric: .strength) == 40)
        #expect(SessionLogTarget.mainValue(of: s, metric: .duration) == 30)
        #expect(SessionLogTarget.mainValue(of: s, metric: .distanceDuration) == 5)
    }

    @Test
    func aRunWithTimeOnlyHasNoDistancePoint() {
        let s = WorkoutSession(durationSeconds: 1_500, date: date(1))
        #expect(SessionLogTarget.mainValue(of: s, metric: .distanceDuration) == nil)
    }
}
