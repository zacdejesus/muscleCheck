//
//  DayLogView.swift
//  MuscleCheck
//
//  One day from History, editable: what was logged, grouped by muscle group, plus "+ Add"
//  to log an existing exercise (or a group without exercises) on that day. Nothing is
//  created here — groups and exercises come from the home. Logging anything marks the
//  group trained that day; deleting a group's last log that day un-marks it.
//

import SwiftUI

/// What the day screen can change. Closures instead of the view model, so History stays
/// decoupled from `ContentViewModel` (which owns persistence, the widget and analytics).
struct DayLogActions {
    var logExercise: (Exercise, SessionInput, MuscleEntry, Date) -> Void
    var logGroup: (MuscleEntry, SessionInput?, Date) -> Void
    var deleteExerciseLog: (Exercise, MuscleEntry, Date) -> Void
    var unmarkGroup: (MuscleEntry, Date) -> Void
    /// Name, metric, icon from the editor the session log's title opens.
    var editExercise: (Exercise, String, MetricType, String, MuscleEntry) -> Void

    /// For previews: a read-only History.
    static let none = DayLogActions(
        logExercise: { _, _, _, _ in }, logGroup: { _, _, _ in },
        deleteExerciseLog: { _, _, _ in }, unmarkGroup: { _, _ in },
        editExercise: { _, _, _, _, _ in })
}

struct DayLogView: View {
    let date: Date
    let entries: [MuscleEntry]
    let actions: DayLogActions

    @Environment(\.dismiss) private var dismiss
    @State private var logging: LogTarget?

    /// What the session log sheet opens for.
    private enum LogTarget: Identifiable {
        case exercise(Exercise, MuscleEntry)
        case group(MuscleEntry)

        var id: String {
            switch self {
            case .exercise(let ex, _): "ex-\(ex.id)"
            case .group(let g): "group-\(g.id)"
            }
        }
    }

    private var calendar: Calendar { Date.appCalendar }

    private func isOnDay(_ s: WorkoutSession) -> Bool {
        calendar.isDate(s.date, inSameDayAs: date)
    }

    private var sortedEntries: [MuscleEntry] {
        entries.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// Groups trained that day (their own session, or any exercise logged that day).
    private var loggedGroups: [MuscleEntry] {
        sortedEntries.filter { g in
            g.sessions.contains(where: isOnDay) || g.exercises.contains { $0.sessions.contains(where: isOnDay) }
        }
    }

    private func exercisesLogged(in group: MuscleEntry) -> [(Exercise, WorkoutSession)] {
        group.exercises.compactMap { ex in ex.sessions.first(where: isOnDay).map { (ex, $0) } }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(loggedGroups) { group in
                    Section {
                        let logged = exercisesLogged(in: group)
                        if logged.isEmpty {
                            groupOnlyRow(group)
                        } else {
                            ForEach(logged, id: \.0.id) { ex, session in
                                exerciseRow(ex, session: session, group: group)
                            }
                        }
                    } header: {
                        Label(group.name, systemImage: group.icon)
                            .font(.appSubheadline.bold())
                            .foregroundStyle(Color.brand)
                            .textCase(nil)
                    }
                }
            }
            .overlay {
                if loggedGroups.isEmpty {
                    ContentUnavailableView(
                        LocalizedStringKey("history_day_empty_title"),
                        systemImage: "calendar.badge.plus",
                        description: Text("history_day_empty_description")
                    )
                }
            }
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).day()).sentenceCased())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("history_day_done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    addMenu
                }
            }
            .sheet(item: $logging) { target in
                switch target {
                case .exercise(let ex, let group):
                    SessionLogView(target: SessionLogTarget(exercise: ex, date: date), editable: ex,
                                   onEdit: { name, metric, icon in actions.editExercise(ex, name, metric, icon, group) }) { input in
                        actions.logExercise(ex, input, group, date)
                    }
                case .group(let group):
                    SessionLogView(target: SessionLogTarget(group: group, date: date)) { input in
                        actions.logGroup(group, input, date)
                    }
                }
            }
            .tint(Color.brand)
        }
    }

    // MARK: - Rows

    private func exerciseRow(_ ex: Exercise, session: WorkoutSession, group: MuscleEntry) -> some View {
        Button { logging = .exercise(ex, group) } label: {
            HStack {
                Text(ex.name)
                Spacer()
                if let value = Self.valueText(metric: ex.metric, session: session) {
                    Text(value)
                        .font(.appCaption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day.exercise.\(ex.name)")
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { actions.deleteExerciseLog(ex, group, date) } label: {
                Label("history_delete_log", systemImage: "trash")
            }
        }
    }

    /// A group trained that day with no exercise logged: "Trained", or its own value.
    private func groupOnlyRow(_ group: MuscleEntry) -> some View {
        let session = group.sessions.first(where: isOnDay)
        return Button {
            if group.metric != .none { logging = .group(group) }
        } label: {
            HStack {
                Text("history_trained")
                    .foregroundStyle(.secondary)
                Spacer()
                if let session, let value = Self.valueText(metric: group.metric, session: session) {
                    Text(value)
                        .font(.appCaption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day.group.\(group.name)")
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { actions.unmarkGroup(group, date) } label: {
                Label("history_delete_log", systemImage: "trash")
            }
        }
    }

    /// "+ Add": every group; a group with exercises opens a submenu of them.
    private var addMenu: some View {
        Menu {
            ForEach(sortedEntries) { group in
                if group.exercises.isEmpty {
                    Button {
                        if group.metric == .none {
                            actions.logGroup(group, nil, date)
                        } else {
                            logging = .group(group)
                        }
                    } label: {
                        Label(group.name, systemImage: group.icon)
                    }
                } else {
                    Menu {
                        ForEach(group.exercises) { ex in
                            Button(ex.name) { logging = .exercise(ex, group) }
                        }
                    } label: {
                        Label(group.name, systemImage: group.icon)
                    }
                }
            }
        } label: {
            Label("history_add_to_day", systemImage: "plus")
        }
        .accessibilityIdentifier("day.add")
    }

    /// "40 kg · 3×8", "45 min", "5.2 km · 32 min".
    static func valueText(metric: MetricType, session s: WorkoutSession) -> String? {
        guard let label = SessionFormatting.label(
            metric: metric == .none ? .strength : metric,
            weightKg: s.weight, durationSeconds: s.durationSeconds, distanceMeters: s.distanceMeters)
        else { return nil }
        if let sets = s.sets, let reps = s.reps { return "\(label) · \(sets)×\(reps)" }
        return label
    }
}
