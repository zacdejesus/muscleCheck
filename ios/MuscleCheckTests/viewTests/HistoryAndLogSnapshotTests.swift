//
//  HistoryAndLogSnapshotTests.swift
//  MuscleCheckTests
//
//  History's week list (every day, empty ones as Rest), the day sheet for editing a past
//  day, and the session log with its progress line and "Last time" (#69). All dates are
//  fixed, so these references don't depend on the day they run. See SnapshotSupport.swift
//  for the recording device.
//

import Testing
import SnapshotTesting
import SwiftUI
@testable import MuscleCheck

@MainActor
@Suite("History and session log snapshots")
struct HistoryAndLogSnapshotTests {

    /// Monday 2026-03-02.
    private let monday = Fixture.date(2026, 3, 2)

    private func day(_ offset: Int) -> Date {
        Date.appCalendar.date(byAdding: .day, value: offset, to: monday)!
    }

    // MARK: - History week

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func weekWithRestDays(style: UIUserInterfaceStyle) {
        let chest = MuscleEntry(name: "Chest")
        let triceps = MuscleEntry(name: "Triceps")
        let yoga = MuscleEntry(name: "Yoga", category: ActivityCategory.yoga.rawValue, icon: ActivityCategory.yoga.defaultIcon)

        let week = WeekDetailSection(days: [
            DayActivities(date: day(0), activities: [
                DayActivity(entry: chest, weightKg: 60),
                DayActivity(entry: triceps, weightKg: nil),
            ]),
            DayActivities(date: day(1), activities: []),
            DayActivities(date: day(2), activities: [DayActivity(entry: yoga, weightKg: nil)]),
            DayActivities(date: day(3), activities: []),
        ])

        assertSnapshot(of: week.padding(.vertical).phoneWidth(), as: Snap.fitting(style), named: style.name)
    }

    // MARK: - Past day sheet

    @Test
    func pastDayWithExerciseAndGroup() {
        let legs = MuscleEntry(name: "Legs")
        let squat = legs.addExercise(name: "Sentadilla", metric: .strength, icon: "figure.strengthtraining.traditional")
        legs.logExercise(id: squat.id, input: SessionInput(weightKg: 80, sets: 4, reps: 6), date: day(2))
        let abs = MuscleEntry(name: "Abs")
        abs.markTrained(on: day(2))

        let sheet = DayLogView(date: day(2), entries: [legs, abs], actions: .none)
        assertSnapshot(of: AnyView(sheet), as: Snap.fullScreen())
    }

    @Test
    func pastDayEmpty() {
        let sheet = DayLogView(date: day(1), entries: [MuscleEntry(name: "Back")], actions: .none)
        assertSnapshot(of: AnyView(sheet), as: Snap.fullScreen())
    }

    // MARK: - Session log

    @Test
    func sessionLogWithProgress() {
        let sessions = [
            WorkoutSession(weight: 30, sets: 3, reps: 10, date: day(-21)),
            WorkoutSession(weight: 32.5, sets: 3, reps: 10, date: day(-14)),
            WorkoutSession(weight: 35, sets: 3, reps: 8, date: day(-7)),
            WorkoutSession(weight: 37.5, sets: 3, reps: 8, date: day(0)),
        ]
        let target = SessionLogTarget(title: "Press militar", metric: .strength, sessions: sessions, date: day(7))
        let log = SessionLogView(target: target, onSave: { _ in })
        assertSnapshot(of: AnyView(log), as: Snap.fullScreen())
    }

    @Test
    func sessionLogFirstTime() {
        let target = SessionLogTarget(title: "Elevaciones laterales", metric: .strength, sessions: [], date: day(0))
        let log = SessionLogView(target: target, onSave: { _ in })
        assertSnapshot(of: AnyView(log), as: Snap.fullScreen())
    }

    @Test
    func sessionLogCardio() {
        let sessions = [
            WorkoutSession(durationSeconds: 25 * 60, distanceMeters: 4_000, date: day(-7)),
            WorkoutSession(durationSeconds: 28 * 60, distanceMeters: 4_800, date: day(0)),
        ]
        let target = SessionLogTarget(title: "Running", metric: .distanceDuration, sessions: sessions, date: day(7))
        let log = SessionLogView(target: target, onSave: { _ in })
        assertSnapshot(of: AnyView(log), as: Snap.fullScreen())
    }
}
