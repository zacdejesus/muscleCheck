//
//  CoachSnapshotTests.swift
//  MuscleCheckTests
//
//  The suggested-day modal with a full day (two blocks of three exercises) and with an
//  error. The suggestion is set on the view model directly: no model runs here. See
//  SnapshotSupport.swift for the recording device.
//

import Testing
import SnapshotTesting
import SwiftUI
@testable import MuscleCheck

@MainActor
@Suite("Coach snapshots")
struct CoachSnapshotTests {

    private let entries = [
        MuscleEntry(name: "Shoulders"),
        MuscleEntry(name: "Chest"),
    ]

    private func modal(_ configure: (RoutineCoachViewModel) -> Void) -> AnyView {
        let viewModel = RoutineCoachViewModel(analytics: SpyAnalytics())
        configure(viewModel)
        return AnyView(
            RoutineSuggestionView(viewModel: viewModel, entries: entries)
                .environment(\.animatesExercisePictograms, false)
        )
    }

    @Test
    func fullDay() {
        let view = modal { vm in
            vm.routineSuggestion = RoutineSuggestion(
                focus: "Día de empuje: hombros y pecho",
                blocks: [
                    .init(groupName: "Shoulders", exercises: ["Press militar con mancuernas", "Elevaciones laterales", "Press Arnold"]),
                    .init(groupName: "Chest", exercises: ["Press de banca con barra", "Press inclinado con mancuernas", "Aperturas en polea"]),
                ],
                rationale: "Hombros y pecho trabajan juntos, y no los entrenaste hace poco."
            )
        }
        assertSnapshot(of: view, as: Snap.fullScreen())
    }

    @Test
    func errorWithoutSuggestion() {
        let view = modal { vm in
            vm.routineSuggestion = nil
            vm.routineError = String(localized: "ERROR_GENERATING_ROUTINE")
        }
        assertSnapshot(of: view, as: Snap.fullScreen())
    }
}
