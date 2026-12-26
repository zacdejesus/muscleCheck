//
//  CoachArmView.swift
//  MuscleCheck
//
//  The coach's face: an arm that flexes and relaxes while the coach is thinking, and stays
//  flexed otherwise. Drawn with Canvas, like the exercise pictograms, so there are no image
//  assets. The tile and the button style next to it are the only places the coach gradient
//  is used: that's what makes it mean "the coach did this".
//

import SwiftUI

/// The arm on its gradient tile.
struct CoachArmView: View {
    var size: CGFloat
    var isWorking = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animatesExercisePictograms) private var animates
    @State private var start = Date.now

    var body: some View {
        Group {
            if isWorking && animates && !reduceMotion {
                TimelineView(.animation) { timeline in
                    arm(flex: FlexingArm.flex(elapsed: timeline.date.timeIntervalSince(start)))
                }
            } else {
                arm(flex: 1)
            }
        }
        .frame(width: size, height: size)
        .background(LinearGradient.coach)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .onChange(of: isWorking) { _, working in
            if working { start = .now }
        }
        // Decorative: the text next to it says what the coach is doing.
        .accessibilityHidden(true)
    }

    private func arm(flex: CGFloat) -> some View {
        Canvas { context, canvas in
            let frame = FlexingArm.frame
            let scale = min(canvas.width, canvas.height) / frame.width
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -frame.minX, y: -frame.minY)
            for path in FlexingArm.silhouette(flex: flex) {
                context.fill(path, with: .color(.coachInk))
            }
            // Cut out, so the gradient shows through and the fist reads as a fist.
            context.blendMode = .destinationOut
            context.stroke(FlexingArm.fingerGaps(flex: flex), with: .color(.black),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }
}

/// The coach's own button: gradient capsule with dark text, readable on both ends of it.
struct CoachButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.coachInk)
            .tint(Color.coachInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(LinearGradient.coach, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed || !isEnabled ? 0.7 : 1)
    }
}

/// Home's way into the coach. Before a suggestion: the question the user already has ("What
/// should I train today?") and why to trust the answer (it's built from their week). After:
/// today's pair and how much is in it.
struct CoachBanner: View {
    let suggestion: RoutineSuggestion?
    let action: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var armSize: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CoachArmView(size: armSize)
                VStack(alignment: .leading, spacing: 2) {
                    if let suggestion, !suggestion.blocks.isEmpty {
                        Text(String(format: NSLocalizedString("today_suggestion_ready", comment: ""),
                                    suggestion.blocks.map(\.groupName).joined(separator: " + ")))
                            .font(.appSubheadline.weight(.semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text("today_suggestion_detail \(suggestion.blocks.reduce(0) { $0 + $1.exercises.count })")
                            .font(.appCaption)
                            .foregroundStyle(Color.textSecondary)
                    } else {
                        Text("today_suggestion_question")
                            .font(.appSubheadline.weight(.semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text("today_suggestion_why")
                            .font(.appCaption)
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(LinearGradient.coach, lineWidth: 1.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    VStack(spacing: 24) {
        CoachArmView(size: 168, isWorking: true)
        CoachBanner(suggestion: nil) {}
        Button("ai_coach_another") {}
            .buttonStyle(CoachButtonStyle())
    }
    .padding()
}
