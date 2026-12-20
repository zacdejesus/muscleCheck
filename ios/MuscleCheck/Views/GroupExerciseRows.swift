//
//  GroupExerciseRows.swift
//  MuscleCheck — Feature: exercises inside a group (Fase 2)
//
//  The rows a group unfolds into on the home list: its exercises with their last values
//  (tap one to log it) and "add exercise". They are plain `List` rows, not a nested view,
//  so each exercise keeps its own swipe actions. The weekly CHECK stays on the group
//  row — unfolding is never required to mark the group trained. Logging an exercise here
//  also marks the group trained today.
//
//  Adding is inline: "Add exercise" turns into a name + optional value row, and the new
//  exercise takes the group's metric and icon. Changing those later is "Edit".
//

import SwiftUI

struct GroupExerciseRows: View {
    let entry: MuscleEntry
    /// Log an exercise's session (kg/s/m). The VM persists + marks the group trained.
    var onLog: (Exercise, SessionInput) -> Void
    /// Name, metric, icon and an optional first value typed in the inline row.
    var onAddExercise: (String, MetricType, String, SessionInput?) -> Void
    /// Name, metric, icon from the edit sheet.
    var onEditExercise: (Exercise, String, MetricType, String) -> Void
    var onDeleteExercise: (Exercise) -> Void

    @State private var logging: Exercise?
    @State private var editing: Exercise?
    @State private var isAdding = false
    @State private var newName = ""
    @State private var newValue = ""
    @FocusState private var focus: AddField?

    private enum AddField { case name, value }

    /// Aligns the nested rows with the group's name, past its icon tile.
    private static let insets = EdgeInsets(top: 0, leading: 60, bottom: 0, trailing: 20)

    /// New exercises inherit the group's metric; a check-only group defaults to strength.
    private var newMetric: MetricType { entry.metric == .none ? .strength : entry.metric }
    private let unit: WeightUnit = UserDefaultsManager.shared.weightUnit

    var body: some View {
        ForEach(entry.exercises) { ex in
            Button { logging = ex } label: { exerciseRow(ex) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("group.exercise.\(ex.name)")
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { onDeleteExercise(ex) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button { editing = ex } label: {
                        Label("group_edit_exercise", systemImage: "pencil")
                    }
                }
                .contextMenu {
                    Button { editing = ex } label: {
                        Label("group_edit_exercise", systemImage: "pencil")
                    }
                    Button(role: .destructive) { onDeleteExercise(ex) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .listRowInsets(Self.insets)
                .listRowSeparator(.hidden)
        }

        Group {
            if isAdding {
                addRow
            } else {
                Button {
                    isAdding = true
                    focus = .name
                } label: {
                    Label("group_add_exercise", systemImage: "plus")
                        .font(.appSubheadline)
                        .foregroundStyle(Color.brand)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("group.addExercise")
            }
        }
        .listRowInsets(Self.insets)
        .listRowSeparator(.hidden, edges: .top)
        .sheet(item: $logging) { ex in
            SessionLogView(target: SessionLogTarget(exercise: ex), editable: ex,
                           onEdit: { name, metric, icon in onEditExercise(ex, name, metric, icon) }) { input in
                onLog(ex, input)
            }
        }
        .sheet(item: $editing) { ex in
            ExerciseFormView(exercise: ex) { name, metric, icon in
                onEditExercise(ex, name, metric, icon)
            }
        }
    }

    private func exerciseRow(_ ex: Exercise) -> some View {
        HStack(spacing: 12) {
            Text(ex.name)
                .font(.appSubheadline)
            Spacer()
            if let summary = ex.summary {
                Text(summary)
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
    }

    // MARK: - Inline add

    /// Name (Return creates) + optional value in the group's metric + confirm / close.
    /// Closes after creating: kept open, the cleared field could get the old text back from
    /// the keyboard and create the exercise twice when focus left it.
    private var addRow: some View {
        HStack(spacing: 8) {
            TextField("group_exercise_name_placeholder", text: $newName)
                .font(.appSubheadline)
                .focused($focus, equals: .name)
                .submitLabel(.done)
                .onSubmit(create)
                .accessibilityIdentifier("group.exerciseName")
            if newMetric != .none {
                TextField("0", text: $newValue)
                    .font(.appSubheadline)
                    .keyboardType(newMetric == .duration ? .numberPad : .decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 52)
                    .focused($focus, equals: .value)
                    .accessibilityIdentifier("group.exerciseValue")
                Text(valueSuffix)
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
            }
            Button(action: create) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.brand)
            .disabled(trimmedName.isEmpty)
            .accessibilityIdentifier("group.exerciseConfirm")
            .accessibilityLabel(Text("add_create_confirm"))
            Button(action: closeAdd) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("cancel"))
        }
        .frame(minHeight: 36)
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var valueSuffix: String {
        switch newMetric {
        case .none, .strength: unit.displayLabel
        case .duration: "min"
        case .distanceDuration: "km"
        }
    }

    /// The typed value in canonical units (kg / seconds / meters); nil when empty or zero,
    /// and then the exercise is created without a session.
    private var initialInput: SessionInput? {
        guard let parsed = WeightUnit.parse(newValue) else { return nil }
        switch newMetric {
        case .none, .strength: return SessionInput(weightKg: unit.toKg(parsed))
        case .duration: return SessionInput(durationSeconds: Int(parsed) * 60)
        case .distanceDuration: return SessionInput(distanceMeters: parsed * 1000)
        }
    }

    private func create() {
        guard !trimmedName.isEmpty else {
            closeAdd()
            return
        }
        let name = trimmedName, input = initialInput
        closeAdd()
        onAddExercise(name, newMetric, entry.icon, input)
    }

    private func closeAdd() {
        newName = ""
        newValue = ""
        focus = nil
        isAdding = false
    }
}

/// Edit an exercise's name, metric and icon. Its logged sessions are untouched.
struct ExerciseFormView: View {
    var onSave: (String, MetricType, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var metric: MetricType
    @State private var icon: String

    init(exercise: Exercise, onSave: @escaping (String, MetricType, String) -> Void) {
        self.onSave = onSave
        _name = State(initialValue: exercise.name)
        _metric = State(initialValue: exercise.metric == .none ? .strength : exercise.metric)
        _icon = State(initialValue: exercise.icon)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("group_exercise_name_placeholder", text: $name)
                        .accessibilityIdentifier("group.editName")
                    Picker("add_metric_question", selection: $metric) {
                        ForEach(MetricType.allCases.filter { $0 != .none }) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section("select_icon") {
                    IconGridPicker(selectedIcon: $icon)
                }
            }
            .navigationTitle("group_edit_exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("save") {
                        onSave(name, metric, icon)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("group.editConfirm")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel") { dismiss() }
                }
            }
            .tint(Color.brand)
        }
    }
}
