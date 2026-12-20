//
//  MuscleEntryExerciseTests.swift
//  MuscleCheckTests — Feature: exercises inside a group (Fase 2)
//
//  The group owns exercises; logging one must also mark the GROUP trained (so the
//  check/streak/stats keep reading the group's sessions), and the row summary must
//  reflect the exercises.
//

import Testing
@testable import MuscleCheck
import Foundation

struct MuscleEntryExerciseTests {

    @Test
    func addAndDeleteExercise() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let ex = group.addExercise(name: "Peso muerto", metric: .strength, icon: "x")
        #expect(group.exercises.count == 1)
        #expect(group.exercises.first?.name == "Peso muerto")

        group.deleteExercise(id: ex.id)
        #expect(group.exercises.isEmpty)
    }

    @Test
    func addingAnExistingNameReturnsTheSameExercise() {
        let group = MuscleEntry(name: "Pecho", category: "gym")
        let first = group.addExercise(name: "Press banca", metric: .strength, icon: "x")
        let again = group.addExercise(name: " press BANCA ", metric: .strength, icon: "x")
        #expect(again.id == first.id)
        #expect(group.exercises.count == 1)
    }

    @Test
    func updateExerciseKeepsSessionsAndIgnoresBlankNames() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let ex = group.addExercise(name: "Peso muerto", metric: .strength, icon: "x")
        group.logExercise(id: ex.id, input: SessionInput(weightKg: 100))

        group.updateExercise(id: ex.id, name: "  Sentadilla  ", metric: .duration, icon: "y")
        #expect(group.exercises.first?.name == "Sentadilla")
        #expect(group.exercises.first?.metric == .duration)
        #expect(group.exercises.first?.icon == "y")
        #expect(group.exercises.first?.sessions.count == 1)

        group.updateExercise(id: ex.id, name: "   ", metric: .duration, icon: "y")
        #expect(group.exercises.first?.name == "Sentadilla")
    }

    @Test
    func deletingTheLastExerciseLogOfADayUnmarksTheGroupThatDay() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let squat = group.addExercise(name: "Sentadilla", metric: .strength, icon: "x")
        let press = group.addExercise(name: "Prensa", metric: .strength, icon: "x")
        let tuesday = Date().addingTimeInterval(-3 * 86_400)
        group.logExercise(id: squat.id, input: SessionInput(weightKg: 80), date: tuesday)
        group.logExercise(id: press.id, input: SessionInput(weightKg: 120), date: tuesday)

        group.deleteExerciseLog(id: squat.id, on: tuesday)
        #expect(group.sessions.count == 1)          // press still logged → still trained

        group.deleteExerciseLog(id: press.id, on: tuesday)
        #expect(group.sessions.isEmpty)
        #expect(group.exercises.allSatisfy { $0.sessions.isEmpty })
    }

    @Test
    func markAndUnmarkAPastDay() {
        let yoga = MuscleEntry(name: "Yoga", category: "yoga")
        let day = Date().addingTimeInterval(-10 * 86_400)
        yoga.markTrained(on: day)
        yoga.markTrained(on: day)
        #expect(yoga.sessions.count == 1)

        yoga.unmarkTrained(on: day)
        #expect(yoga.sessions.isEmpty)
    }

    @Test
    func pastDaysAreStoredAtNoonAndTodayKeepsItsTime() {
        let cal = Date.appCalendar
        let now = cal.date(bySettingHour: 7, minute: 30, second: 0, of: Date())!
        #expect(ContentViewModel.logDate(for: now, now: now) == now)
        let past = cal.date(byAdding: .day, value: -2, to: now)!
        #expect(cal.component(.hour, from: ContentViewModel.logDate(for: past, now: now)) == 12)
    }

    @Test
    func loggingAnExerciseMarksTheGroupTrained() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let ex = group.addExercise(name: "Peso muerto", metric: .strength, icon: "x")

        group.logExercise(id: ex.id, input: SessionInput(weightKg: 100, sets: 3, reps: 8))

        // Exercise carries the value...
        #expect(group.exercises.first?.lastWeight == 100)
        #expect(group.exercises.first?.sessions.count == 1)
        // ...and the group is trained today (drives check / streak / stats).
        #expect(group.isChecked)
        #expect(group.sessions.contains { Date.appCalendar.isDateInToday($0.date) })
    }

    @Test
    func loggingTwiceSameDayUpdatesInPlace() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let ex = group.addExercise(name: "Peso muerto", metric: .strength, icon: "x")

        group.logExercise(id: ex.id, input: SessionInput(weightKg: 100))
        group.logExercise(id: ex.id, input: SessionInput(weightKg: 110))

        #expect(group.exercises.first?.sessions.count == 1)   // no duplicate for today
        #expect(group.exercises.first?.lastWeight == 110)
    }

    @Test
    func summaryShowsMostRecentExercise() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let cal = Date.appCalendar
        let deadlift = group.addExercise(name: "Peso muerto", metric: .strength, icon: "x")
        let hip = group.addExercise(name: "Hip thrust", metric: .strength, icon: "x")

        // Deadlift logged earlier, hip thrust just now → hip thrust is "most recent".
        group.logExercise(id: deadlift.id, input: SessionInput(weightKg: 100),
                          date: cal.date(byAdding: .day, value: -1, to: Date())!)
        group.logExercise(id: hip.id, input: SessionInput(weightKg: 80))

        let summary = group.exercisesSummary ?? ""
        #expect(summary.contains("Hip thrust"))   // most recently logged
        #expect(summary.contains("80"))
    }

    @Test
    func overdueAfterMoreThanAWeekWithoutSessions() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        let cal = Date.appCalendar
        let now = Date()
        #expect(group.daysSinceLastSession(now: now) == nil)
        #expect(!group.isOverdue(now: now))

        group.addSession(cal.date(byAdding: .day, value: -7, to: now)!)
        #expect(group.daysSinceLastSession(now: now) == 7)
        #expect(!group.isOverdue(now: now))

        let later = cal.date(byAdding: .day, value: 2, to: now)!
        #expect(group.daysSinceLastSession(now: later) == 9)
        #expect(group.isOverdue(now: later))
    }

    @Test
    func emptyGroupSummaryFallsBackToGroupValue() {
        let group = MuscleEntry(name: "Piernas", category: "gym")
        #expect(group.exercises.isEmpty)
        // No exercises, no group session → nothing to summarize.
        #expect(group.exercisesSummary == nil)
    }
}
