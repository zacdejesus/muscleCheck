//
//  HomeSnapshotTests.swift
//  MuscleCheckTests
//
//  The home after the cross-off restructure (#68): a group row in each state, the
//  unfolded exercises, the streak card with "N/M this week", the bottom bar and the empty
//  state. Rows read the live clock ("this week", "N days ago"), so their fixtures are
//  built relative to now. See SnapshotSupport.swift for the recording device.
//

import Testing
import SnapshotTesting
import SwiftUI
@testable import MuscleCheck

@MainActor
@Suite("Home snapshots")
struct HomeSnapshotTests {

    // MARK: - Fixtures

    /// A gym group with one exercise logged at 40 kg, `daysAgo` days ago.
    private func gymGroup(_ name: String, exercise: String = "Press banca", daysAgo: Int?) -> MuscleEntry {
        let group = MuscleEntry(name: name, category: ActivityCategory.gym.rawValue)
        let ex = group.addExercise(name: exercise, metric: .strength, icon: "figure.strengthtraining.traditional")
        if let daysAgo {
            group.logExercise(id: ex.id, input: SessionInput(weightKg: 40, sets: 3, reps: 8), date: Fixture.daysAgo(daysAgo))
        }
        return group
    }

    private func row(_ entry: MuscleEntry, expanded: Bool = false) -> MuscleEntryRowView {
        MuscleEntryRowView(entry: entry, isExpanded: expanded, onTap: { _ in })
    }

    // MARK: - Group row

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func rowNeverTrained(style: UIUserInterfaceStyle) {
        let entry = MuscleEntry(name: "Back", category: ActivityCategory.gym.rawValue)
        assertSnapshot(of: row(entry).padding().phoneWidth(), as: Snap.fitting(style), named: style.name)
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func rowCrossedOffToday(style: UIUserInterfaceStyle) {
        let entry = gymGroup("Chest", daysAgo: 0)
        assertSnapshot(of: row(entry).padding().phoneWidth(), as: Snap.fitting(style), named: style.name)
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func rowOverdueShowsDaysAgo(style: UIUserInterfaceStyle) {
        let entry = gymGroup("Shoulders", daysAgo: 17)
        assertSnapshot(of: row(entry).padding().phoneWidth(), as: Snap.fitting(style), named: style.name)
    }

    @Test
    func rowCheckOnlyActivity() {
        let entry = MuscleEntry(
            name: "Yoga",
            category: ActivityCategory.yoga.rawValue,
            icon: ActivityCategory.yoga.defaultIcon
        )
        entry.markTrained(on: Date())
        assertSnapshot(of: row(entry).padding().phoneWidth(), as: Snap.fitting())
    }

    @Test
    func rowExpandedChevron() {
        let entry = gymGroup("Legs", exercise: "Sentadilla", daysAgo: 3)
        assertSnapshot(of: row(entry, expanded: true).padding().phoneWidth(), as: Snap.fitting())
    }

    // MARK: - Unfolded exercises

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func unfoldedGroupExercises(style: UIUserInterfaceStyle) {
        let group = MuscleEntry(name: "Legs", category: ActivityCategory.gym.rawValue)
        let squat = group.addExercise(name: "Sentadilla", metric: .strength, icon: "figure.strengthtraining.traditional")
        group.logExercise(id: squat.id, input: SessionInput(weightKg: 82.5, sets: 4, reps: 6), date: Fixture.daysAgo(2))
        _ = group.addExercise(name: "Zancadas", metric: .strength, icon: "figure.strengthtraining.traditional")

        let list = List {
            GroupExerciseRows(
                entry: group,
                onLog: { _, _ in },
                onAddExercise: { _, _, _, _ in },
                onEditExercise: { _, _, _, _ in },
                onDeleteExercise: { _ in }
            )
        }
        .frame(width: Snap.phoneWidth, height: 260)

        assertSnapshot(of: AnyView(list), as: Snap.fitting(style), named: style.name)
    }

    // MARK: - Streak card

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func streakCardWithWeekProgress(style: UIUserInterfaceStyle) {
        // Trained this week and each of the two weeks before: a 3-week streak.
        let group = MuscleEntry(name: "Back", category: ActivityCategory.gym.rawValue)
        for week in 0..<3 { group.markTrained(on: Fixture.daysAgo(week * 7)) }
        let viewModel = StreakViewModel()
        viewModel.update(with: [group])

        let card = StreakCardView(viewModel: viewModel, weekDone: 2, weekTotal: 5).padding()
        assertSnapshot(of: card.phoneWidth(), as: Snap.fitting(style), named: style.name)
    }

    @Test
    func streakCardEmpty() {
        let card = StreakCardView(viewModel: StreakViewModel(), weekDone: 0, weekTotal: 0).padding()
        assertSnapshot(of: card.phoneWidth(), as: Snap.fitting())
    }

    // MARK: - Bottom bar and empty state

    @Test(arguments: [true, false])
    func bottomBar(showsScan: Bool) {
        // Liquid Glass buttons are drawn by the system compositor: a layer render leaves
        // them out, so this one draws the window hierarchy instead.
        let bar = HomeActionBar(showsScan: showsScan, onScan: {}, onAdd: {})
            .frame(width: Snap.phoneWidth, height: 110)
            .background(Color(.systemGroupedBackground))
        let strategy = Snapshotting<AnyView, UIImage>.image(
            drawHierarchyInKeyWindow: true,
            precision: Snap.precision,
            perceptualPrecision: Snap.perceptualPrecision,
            layout: .fixed(width: Snap.phoneWidth, height: 110),
            traits: Snap.traits(.light)
        )
        assertSnapshot(of: AnyView(bar), as: strategy, named: showsScan ? "scanAndAdd" : "addOnly")
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func emptyState(style: UIUserInterfaceStyle) {
        assertSnapshot(of: EmptyStateView().phoneWidth(), as: Snap.fitting(style), named: style.name)
    }
}

extension UIUserInterfaceStyle {
    /// Name for the reference file of a light/dark argument.
    var name: String { self == .dark ? "dark" : "light" }
}
