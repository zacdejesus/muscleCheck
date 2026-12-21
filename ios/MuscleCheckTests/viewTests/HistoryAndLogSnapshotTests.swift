//
//  HistoryAndLogSnapshotTests.swift
//  MuscleCheckTests
//
//  The History screen with its summary cards and "What you train most", History's week
//  list (every day, empty ones as Rest), the day sheet for editing a past day, and the
//  session log with its progress line and "Last time" (#69). All dates are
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

    // MARK: - History screen

    /// Sunday 2026-03-08: the whole week is in the past, so every day is listed.
    private var sunday: Date { day(6) }

    /// A few weeks of mixed training so every block of the screen has content.
    private func historyEntries() -> [MuscleEntry] {
        let chest = MuscleEntry(name: "Chest")
        let back = MuscleEntry(name: "Back")
        let legs = MuscleEntry(name: "Legs")
        let yoga = MuscleEntry(name: "Yoga", category: ActivityCategory.yoga.rawValue, icon: ActivityCategory.yoga.defaultIcon)
        for offset in [-26, -19, -12, -5, 0, 3] { chest.markTrained(on: day(offset)) }
        for offset in [-24, -17, -10, 1, 3] { back.markTrained(on: day(offset)) }
        for offset in [-22, -8, 2] { legs.markTrained(on: day(offset)) }
        for offset in [-15, 5] { yoga.markTrained(on: day(offset)) }
        return [chest, back, legs, yoga]
    }

    /// The whole scroll content in one image: cards, calendar, week and "What you train most".
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func historyScreen(style: UIUserInterfaceStyle) {
        let today = sunday
        let screen = HistoryView(entries: historyEntries(), now: { today })
        assertSnapshot(
            of: AnyView(screen),
            as: Snapshotting<AnyView, UIImage>.image(
                precision: Snap.precision,
                perceptualPrecision: Snap.perceptualPrecision,
                layout: .fixed(width: Snap.phoneWidth, height: 1_250),
                traits: Snap.traits(style)
            ),
            named: style.name
        )
    }

    /// As pushed from the home, with its title. Light only (owns a NavigationStack).
    @Test
    func historyScreenWithTitle() {
        let today = sunday
        let screen = NavigationStack { HistoryView(entries: historyEntries(), now: { today }) }
        assertSnapshot(of: AnyView(screen), as: Snap.fullScreen())
    }

    /// Nothing logged yet: no summary and no "What you train most", just the calendar.
    @Test
    func historyScreenEmpty() {
        let today = sunday
        let screen = NavigationStack { HistoryView(entries: [MuscleEntry(name: "Chest")], now: { today }) }
        assertSnapshot(of: AnyView(screen), as: Snap.fullScreen())
    }

    /// Accessibility text sizes stack the cards so the numbers never truncate.
    @Test
    func summaryCardsAtAccessibilitySize() {
        let cards = HistorySummaryCards(totalDays: 128, averagePerWeek: 2.75)
            .padding()
            .environment(\.dynamicTypeSize, .accessibility3)
        assertSnapshot(of: cards.phoneWidth(), as: Snap.fitting())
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
