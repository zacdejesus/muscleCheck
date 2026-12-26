//
//  RoutineSuggestionView.swift
//  MuscleCheck
//
//  AI Coach day-suggestion modal (Feature 12). Read-only guidance: it never checks
//  anything — the user marks groups in the main list as always. Free.
//

import SwiftUI

struct RoutineSuggestionView: View {

    @ObservedObject var viewModel: RoutineCoachViewModel
    /// Passed in rather than held by the view model: the coach reads the list to pick
    /// eligible groups, but never owns a second copy of it.
    let entries: [MuscleEntry]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            Group {
                if let suggestion = viewModel.routineSuggestion {
                    suggestionContent(suggestion)
                } else if let error = viewModel.routineError {
                    errorState(error)
                } else {
                    loadingState
                }
            }
            // A light tap when a suggestion lands, first one or "Give me another".
            .sensoryFeedback(.impact(weight: .light), trigger: viewModel.isGeneratingRoutine) { wasGenerating, isGenerating in
                wasGenerating && !isGenerating && viewModel.routineError == nil
            }
            .navigationTitle("ai_coach_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("BUTTON_CLOSE") { dismiss() }
                }
            }
        }
    }

    // MARK: - States

    private var loadingState: some View {
        VStack(spacing: 24) {
            CoachArmView(size: 168, isWorking: true)
            Text("ai_coach_generating")
                .font(.appSubheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.appLargeTitle)
                .foregroundStyle(.secondary)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            // Nothing was suggested yet, so "suggest another" would make no sense.
            coachButton(title: "ai_coach_retry", systemImage: "arrow.clockwise", regenerate: false)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func suggestionContent(_ suggestion: RoutineSuggestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Keeps flexing while the day streams in or another one is on its way.
                CoachArmView(size: 64, isWorking: viewModel.isGeneratingRoutine)
                if !suggestion.focus.isEmpty {
                    Text(suggestion.focus)
                        .font(.appLargeTitle.bold())
                }
                if !suggestion.rationale.isEmpty {
                    Text(suggestion.rationale)
                        .font(.appBody)
                        .foregroundStyle(.secondary)
                }

                // Keyed by group, not position: a regenerated day must get new views,
                // not the old ones refilled with different groups.
                ForEach(suggestion.blocks, id: \.groupName) { block in
                    blockView(block)
                        .transition(arrival)
                }

                // Siri-language mismatch: the on-device model answers in Siri's
                // language regardless of the prompt — tell the user why the text
                // above may not be in their language, and where to fix it.
                if viewModel.aiLanguageMismatch {
                    Label("ai_coach_language_hint", systemImage: "globe")
                        .font(.appFootnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            // Animate only when blocks or rows come and go, not on every streamed token:
            // text growing inside a row would otherwise wobble.
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.2),
                       value: layoutKey(suggestion))
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if viewModel.noOtherOption {
                    Label("ai_coach_no_other_option", systemImage: "info.circle")
                        .font(.appFootnote)
                        .foregroundStyle(.secondary)
                }
                coachButton(title: "ai_coach_another", systemImage: nil, regenerate: true)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private func blockView(_ block: RoutineSuggestion.Block) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(block.groupName)
                .font(.appHeadline)
                .foregroundStyle(Color.brand)
                .accessibilityAddTraits(.isHeader)
            // Keyed by position: the model can repeat an exercise within a block, and
            // duplicate IDs are undefined behaviour in ForEach.
            ForEach(Array(block.exercises.enumerated()), id: \.offset) { _, exercise in
                ExerciseRow(name: exercise, groupIcon: groupIcon(named: block.groupName))
                    .transition(arrival)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// How blocks and rows enter and leave: a short rise with a fade, or just the fade
    /// with Reduce Motion on.
    private var arrival: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12))
    }

    /// The shape of the suggestion: which groups, and how many exercises each.
    private func layoutKey(_ suggestion: RoutineSuggestion) -> [String] {
        suggestion.blocks.map { "\($0.groupName)#\($0.exercises.count)" }
    }

    /// The suggestion only keeps the group's name (it's cached for the day), so the icon is
    /// looked up live; a group renamed or deleted since falls back to the gym icon.
    private func groupIcon(named name: String) -> String {
        entries.first { $0.name == name }?.icon ?? ActivityCategory.gym.defaultIcon
    }

    private func coachButton(title: LocalizedStringKey, systemImage: String?,
                             regenerate: Bool) -> some View {
        Button {
            Task { await viewModel.generateRoutine(from: entries, regenerate: regenerate) }
        } label: {
            HStack {
                if viewModel.isGeneratingRoutine {
                    ProgressView()
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title).fontWeight(.semibold)
            }
        }
        .buttonStyle(CoachButtonStyle())
        .disabled(viewModel.isGeneratingRoutine)
    }
}
