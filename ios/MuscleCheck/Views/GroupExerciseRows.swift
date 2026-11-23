//
//  GroupExerciseRows.swift
//  MuscleCheck — Feature: exercises inside a group (Fase 2)
//
//  The rows a group unfolds into on the home list: its exercises with their last values
//  (tap one to log it) and "add exercise". They are plain `List` rows, not a nested view,
//  so each exercise keeps its own swipe-to-delete. The weekly CHECK stays on the group
//  row — unfolding is never required to mark the group trained. Logging an exercise here
//  also marks the group trained today.
//

import SwiftUI

struct GroupExerciseRows: View {
    let entry: MuscleEntry
    /// Log an exercise's session (kg/s/m). The VM persists + marks the group trained.
    var onLog: (Exercise, SessionInput) -> Void
    /// Name, metric, icon and an optional first value entered in the add form.
    var onAddExercise: (String, MetricType, String, SessionInput?) -> Void
    var onRenameExercise: (Exercise, String) -> Void
    var onDeleteExercise: (Exercise) -> Void

    @State private var editing: Exercise?
    @State private var addingExercise = false
    @State private var renaming: Exercise?
    @State private var newName = ""

    /// Aligns the nested rows with the group's name, past its icon tile.
    private static let insets = EdgeInsets(top: 0, leading: 60, bottom: 0, trailing: 20)

    var body: some View {
        ForEach(entry.exercises) { ex in
            Button { editing = ex } label: { exerciseRow(ex) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("group.exercise.\(ex.name)")
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { onDeleteExercise(ex) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button { startRenaming(ex) } label: {
                        Label("group_rename_exercise", systemImage: "pencil")
                    }
                }
                .contextMenu {
                    Button { startRenaming(ex) } label: {
                        Label("group_rename_exercise", systemImage: "pencil")
                    }
                    Button(role: .destructive) { onDeleteExercise(ex) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .listRowInsets(Self.insets)
                .listRowSeparator(.hidden)
        }

        Button {
            addingExercise = true
        } label: {
            Label("group_add_exercise", systemImage: "plus")
                .font(.appSubheadline)
                .foregroundStyle(Color.brand)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.addExercise")
        .listRowInsets(Self.insets)
        .listRowSeparator(.hidden, edges: .top)
        .sheet(item: $editing) { ex in
            SessionLogView(target: SessionLogTarget(exercise: ex)) { input in
                onLog(ex, input)
            }
        }
        .sheet(isPresented: $addingExercise) {
            AddExerciseToGroupView(defaultMetric: entry.metric, defaultIcon: entry.icon) { name, metric, icon, initial in
                onAddExercise(name, metric, icon, initial)
            }
        }
        .alert("group_rename_exercise", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("group_exercise_name_placeholder", text: $newName)
                .accessibilityIdentifier("group.renameField")
            Button("cancel", role: .cancel) { renaming = nil }
            Button("save") {
                if let ex = renaming { onRenameExercise(ex, newName) }
                renaming = nil
            }
            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func startRenaming(_ ex: Exercise) {
        newName = ex.name
        renaming = ex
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
}

/// Create an exercise inside the current group. Metric/icon default to the group's;
/// name is the only required field (autofocused). The main value (weight, minutes or km)
/// can be entered here too, so a new exercise doesn't need a second trip to log it.
struct AddExerciseToGroupView: View {
    let defaultMetric: MetricType
    let defaultIcon: String
    var onAdd: (String, MetricType, String, SessionInput?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var metric: MetricType
    @State private var icon: String
    @State private var value = ""
    @FocusState private var nameFocused: Bool

    /// Weights are stored in kg; the field is in the user's unit.
    private let unit: WeightUnit = UserDefaultsManager.shared.weightUnit

    init(defaultMetric: MetricType, defaultIcon: String, onAdd: @escaping (String, MetricType, String, SessionInput?) -> Void) {
        self.defaultMetric = defaultMetric
        self.defaultIcon = defaultIcon
        self.onAdd = onAdd
        _metric = State(initialValue: defaultMetric == .none ? .strength : defaultMetric)
        _icon = State(initialValue: defaultIcon)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("group_exercise_name_placeholder", text: $name)
                        .focused($nameFocused)
                        .accessibilityIdentifier("group.exerciseName")
                    Picker("add_metric_question", selection: $metric) {
                        ForEach(MetricType.allCases.filter { $0 != .none }) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
                Section {
                    HStack {
                        TextField(valueLabel, text: $value)
                            .keyboardType(metric == .duration ? .numberPad : .decimalPad)
                            .accessibilityIdentifier("group.exerciseValue")
                        Text(valueSuffix)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("group_exercise_first_value")
                } footer: {
                    Text("group_exercise_first_value_footer")
                }
                Section("select_icon") {
                    IconGridPicker(selectedIcon: $icon)
                }
            }
            .navigationTitle("group_add_exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("add_create_confirm") {
                        onAdd(name, metric, icon, initialInput)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("group.exerciseConfirm")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel") { dismiss() }
                }
            }
            .onAppear { nameFocused = true }
            .tint(Color.brand)
        }
    }

    private var valueLabel: String {
        switch metric {
        case .none, .strength: NSLocalizedString("session_field_weight", comment: "")
        case .duration: NSLocalizedString("session_field_duration", comment: "")
        case .distanceDuration: NSLocalizedString("session_field_distance", comment: "")
        }
    }

    private var valueSuffix: String {
        switch metric {
        case .none, .strength: unit.displayLabel
        case .duration: "min"
        case .distanceDuration: "km"
        }
    }

    /// The typed value in canonical units (kg / seconds / meters), or nil when the
    /// field is empty or zero — then the exercise is created without a session.
    private var initialInput: SessionInput? {
        guard let parsed = Double(value.replacingOccurrences(of: ",", with: ".")), parsed > 0 else { return nil }
        switch metric {
        case .none, .strength: return WeightUnit.parse(value).map { SessionInput(weightKg: unit.toKg($0)) }
        case .duration: return SessionInput(durationSeconds: Int(parsed) * 60)
        case .distanceDuration: return SessionInput(distanceMeters: parsed * 1000)
        }
    }
}
