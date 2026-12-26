//
//  SessionLogView.swift
//  MuscleCheck
//
//  "Registro" — session editor driven by the entry's MetricType. Opens calm (no
//  keyboard): the main value is a big tappable number (tap to type). Strength shows
//  weight + sets/reps steppers; duration shows minutes; distanceDuration shows km
//  with minutes below. Designed for quick entry and consultation of what you did.
//

import SwiftUI
import Charts

/// What SessionLogView edits — decoupled from MuscleEntry so it can drive an exercise or a
/// group, on today or on a past day (History). Everything is resolved up front from the
/// sessions, so the view only formats.
struct SessionLogTarget {
    /// One point of the progress chart: the session's main value in canonical units
    /// (kg, minutes or km).
    struct ProgressPoint: Identifiable {
        let date: Date
        let value: Double
        var id: Date { date }
    }

    let title: String
    let metric: MetricType
    /// The day being logged: today, unless opened from History.
    let date: Date
    /// What the form opens with: that day's session if there is one, else the latest before it.
    let prefill: WorkoutSession?
    let lastTrained: Date?
    /// Latest session before `date` with a value, for the "Last time" line.
    let previous: WorkoutSession?
    /// Main value of the last sessions up to `date`, oldest first.
    let progress: [ProgressPoint]

    init(exercise ex: Exercise, date: Date = Date()) {
        self.init(title: ex.name, metric: ex.metric, sessions: ex.sessions, date: date)
    }

    init(group: MuscleEntry, date: Date) {
        self.init(title: group.name, metric: group.metric, sessions: group.sessions, date: date)
    }

    init(title: String, metric: MetricType, sessions: [WorkoutSession], date: Date, progressLimit: Int = 8) {
        let cal = Date.appCalendar
        let dayStart = cal.startOfDay(for: date)
        let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) ?? date
        let upToDay = sessions.filter { $0.date < dayEnd }.sorted { $0.date < $1.date }
        let before = upToDay.last { $0.date < dayStart && Self.hasValue($0) }

        self.title = title
        self.metric = metric
        self.date = date
        self.prefill = upToDay.last { cal.isDate($0.date, inSameDayAs: date) } ?? before
        self.previous = before
        self.lastTrained = upToDay.last?.date
        self.progress = upToDay
            .compactMap { s in Self.mainValue(of: s, metric: metric).map { ProgressPoint(date: s.date, value: $0) } }
            .suffix(progressLimit)
    }

    private static func hasValue(_ s: WorkoutSession) -> Bool {
        s.weight != nil || s.durationSeconds != nil || s.distanceMeters != nil
    }

    /// kg for strength, minutes for duration, km for distance (a run logged with time only
    /// has no point: distance and time don't share an axis).
    static func mainValue(of s: WorkoutSession, metric: MetricType) -> Double? {
        switch metric {
        case .none, .strength: s.weight
        case .duration: s.durationSeconds.map { Double($0) / 60 }
        case .distanceDuration: s.distanceMeters.map { $0 / 1000 }
        }
    }
}

struct SessionLogView: View {

    let target: SessionLogTarget
    /// Callback receives canonical storage units (kg / seconds / meters).
    /// When set, the title shows a pencil that opens the exercise editor (name, metric,
    /// icon). Tapping the exercise is where people look for it, not only the swipe.
    var editable: Exercise? = nil
    var onEdit: ((String, MetricType, String) -> Void)? = nil
    let onSave: (SessionInput) -> Void

    @State private var weight: String = ""
    @State private var sets: Int = 0
    @State private var reps: Int = 0
    @State private var minutes: String = ""
    @State private var distanceKm: String = ""
    @State private var isEditingExercise = false
    @Environment(\.dismiss) private var dismiss

    /// User-preferred unit, read once. Weights are always stored in kg; we convert at the edges.
    private let unit: WeightUnit = UserDefaultsManager.shared.weightUnit

    /// Parsed weight in the display unit (e.g. lbs if unit == .lbs), one decimal at most.
    private var parsedWeight: Double? {
        WeightUnit.parse(weight)
    }

    private var parsedMinutes: Int? {
        Int(minutes)
    }

    private var parsedKm: Double? {
        Double(distanceKm.replacingOccurrences(of: ",", with: "."))
    }

    private var isValid: Bool {
        switch target.metric {
        case .none:
            return false    // unreachable: the row doesn't open the log for .none
        case .strength:
            return (parsedWeight ?? 0) > 0
        case .duration:
            return (parsedMinutes ?? 0) > 0
        case .distanceDuration:
            // A runner may log only one of the two.
            return (parsedKm ?? 0) > 0 || (parsedMinutes ?? 0) > 0
        }
    }

    /// Date of the most recent recorded session, for the "last trained" subtitle.
    private var lastTrained: Date? { target.lastTrained }

    private var isToday: Bool { Date.appCalendar.isDateInToday(target.date) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 36) {
                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    switch target.metric {
                    case .none, .strength:
                        heroField("0", text: $weight, keyboard: .decimalPad,
                                  suffix: unit.displayLabel, id: "session.weight",
                                  labelKey: "session_field_weight")
                    case .duration:
                        heroField("0", text: $minutes, keyboard: .numberPad,
                                  suffix: "min", id: "session.duration",
                                  labelKey: "session_field_duration")
                    case .distanceDuration:
                        heroField("0", text: $distanceKm, keyboard: .decimalPad,
                                  suffix: "km", id: "session.distance",
                                  labelKey: "session_field_distance")
                    }

                    if !isToday {
                        // Logging a past day from History: say which day, so it's never
                        // mistaken for today.
                        Text(target.date.formatted(.dateTime.weekday(.wide).day().month(.wide)).sentenceCased())
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Color.brand)
                    } else if let lastTrained {
                        Text(String(format: NSLocalizedString("session_last_trained", comment: ""),
                                    lastTrained.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))))
                            .font(.appFootnote)
                            .foregroundStyle(.secondary)
                    }
                }

                switch target.metric {
                case .none, .strength:
                    // Sets / Reps — steppers, no keyboard. Each column takes half the width
                    // so the −/+ controls stay inside the screen bounds.
                    HStack(spacing: 8) {
                        stepperColumn(NSLocalizedString("session_field_sets", comment: ""),
                                      value: $sets, id: "session.sets")
                        stepperColumn(NSLocalizedString("session_field_reps", comment: ""),
                                      value: $reps, id: "session.reps")
                    }
                case .duration:
                    EmptyView()
                case .distanceDuration:
                    // Secondary time input — smaller than the hero, same tap-to-type idea.
                    VStack(spacing: 8) {
                        Text(NSLocalizedString("session_field_duration", comment: ""))
                            .font(.appSubheadline)
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            TextField("0", text: $minutes)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.center)
                                .fixedSize()
                                .font(.system(size: 28, weight: .semibold, design: .rounded))
                                .accessibilityIdentifier("session.duration")
                                .accessibilityLabel(Text(NSLocalizedString("session_field_duration", comment: "")))
                            Text("min")
                                .font(.appSubheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                progressSection

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isEditingExercise) {
                if let editable {
                    ExerciseFormView(exercise: editable) { name, metric, icon in
                        onEdit?(name, metric, icon)
                        // The form below was built for the old name/metric: close it too.
                        dismiss()
                    }
                }
            }
            .toolbar {
                if editable != nil, onEdit != nil {
                    ToolbarItem(placement: .principal) {
                        Button { isEditingExercise = true } label: {
                            HStack(spacing: 6) {
                                Text(target.title)
                                    .font(.appHeadline)
                                    .foregroundStyle(.primary)
                                Image(systemName: "pencil")
                                    .font(.appCaption)
                                    .foregroundStyle(Color.brand)
                            }
                        }
                        .accessibilityLabel(Text("group_edit_exercise"))
                        .accessibilityIdentifier("session.editExercise")
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("save") {
                        onSave(sessionInput())
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear(perform: prefill)
        }
    }

    /// 0/empty means "not recorded" → stored as nil to keep the data clean.
    private func sessionInput() -> SessionInput {
        switch target.metric {
        case .none, .strength:
            return SessionInput(
                weightKg: parsedWeight.map(unit.toKg),
                sets: sets == 0 ? nil : sets,
                reps: reps == 0 ? nil : reps
            )
        case .duration:
            return SessionInput(durationSeconds: parsedMinutes.map { $0 * 60 })
        case .distanceDuration:
            return SessionInput(
                durationSeconds: (parsedMinutes ?? 0) > 0 ? parsedMinutes.map { $0 * 60 } : nil,
                distanceMeters: (parsedKm ?? 0) > 0 ? parsedKm.map { $0 * 1000 } : nil
            )
        }
    }

    /// Prefill so the user can consult/edit what they last did. No auto-focus:
    /// the screen should open as a calm readout, not slam up the keyboard. Every field
    /// comes from the same session, so values from different days are never mixed.
    private func prefill() {
        guard let s = target.prefill else { return }
        switch target.metric {
        case .none, .strength:
            if let kg = s.weight {
                weight = unit.displayNumber(fromKg: kg)
            }
            sets = s.sets ?? 0
            reps = s.reps ?? 0
        case .duration:
            if let seconds = s.durationSeconds {
                minutes = "\(seconds / 60)"
            }
        case .distanceDuration:
            if let meters = s.distanceMeters {
                distanceKm = String(format: "%.1f", meters / 1000)
            }
            if let seconds = s.durationSeconds {
                minutes = "\(seconds / 60)"
            }
        }
    }

    // MARK: - Progress

    /// The trend of the last sessions plus "Last time: 40 kg · 3×8". Shown once there are
    /// two points to draw; the line alone needs at least one previous session.
    @ViewBuilder
    private var progressSection: some View {
        let points = target.progress
        if points.count >= 2 || lastTimeText != nil {
            VStack(alignment: .leading, spacing: 8) {
                if points.count >= 2 {
                    Text("session_progress")
                        .font(.appSubheadline)
                        .foregroundStyle(.secondary)
                    Chart(points) { p in
                        LineMark(x: .value("date", p.date, unit: .day), y: .value("value", chartValue(p.value)))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("date", p.date, unit: .day), y: .value("value", chartValue(p.value)))
                    }
                    .foregroundStyle(Color.brand)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .frame(height: 110)
                    .accessibilityIdentifier("session.progressChart")
                }
                if let lastTimeText {
                    Text(String(format: NSLocalizedString("session_last_time", comment: ""), lastTimeText))
                        .font(.appFootnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("session.lastTime")
                }
            }
            .padding(.horizontal, 8)
        }
    }

    /// kg are shown in the user's unit; minutes and km as they are.
    private func chartValue(_ value: Double) -> Double {
        target.metric == .strength || target.metric == .none ? unit.displayValue(fromKg: value) : value
    }

    /// "40 kg · 3×8", "45 min", "5.2 km · 32 min" for the previous session.
    private var lastTimeText: String? {
        guard let s = target.previous,
              let label = SessionFormatting.label(metric: target.metric == .none ? .strength : target.metric,
                                                  weightKg: s.weight, durationSeconds: s.durationSeconds,
                                                  distanceMeters: s.distanceMeters)
        else { return nil }
        if let sets = s.sets, let reps = s.reps { return "\(label) · \(sets)×\(reps)" }
        return label
    }

    // Main value hero — the value IS the display; tap it to type. Not auto-focused.
    @ViewBuilder
    private func heroField(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType,
                           suffix: String, id: String, labelKey: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .fixedSize()
                .font(.system(size: 64, weight: .semibold, design: .rounded))
                .accessibilityIdentifier(id)
                .accessibilityLabel(Text(NSLocalizedString(labelKey, comment: "")))
            Text(suffix)
                .font(.appTitle2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func stepperColumn(_ title: String, value: Binding<Int>, id: String) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.appSubheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button {
                    if value.wrappedValue > 0 { value.wrappedValue -= 1 }
                } label: {
                    Image(systemName: "minus")
                        .font(.appHeadline)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())
                .disabled(value.wrappedValue == 0)
                .accessibilityIdentifier("\(id).minus")

                Text(value.wrappedValue > 0 ? "\(value.wrappedValue)" : "–")
                    .font(.appTitle2)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(minWidth: 36)
                    .accessibilityIdentifier("\(id).value")

                Button {
                    value.wrappedValue += 1
                } label: {
                    Image(systemName: "plus")
                        .font(.appHeadline)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.bordered)
                .clipShape(Circle())
                .accessibilityIdentifier("\(id).plus")
            }
        }
        .frame(maxWidth: .infinity)
    }
}
