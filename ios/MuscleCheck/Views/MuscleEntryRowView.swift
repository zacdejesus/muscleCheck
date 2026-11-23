//
//  MuscleEntryRowView.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 02/06/2025.
//


import SwiftUI
import TipKit

/// One group on the home list. Two tap zones:
/// - leading (icon + name): the weekly check — the name gets crossed out;
/// - trailing (last value + chevron): unfolds the group's exercises below the row.
/// Check-only activities (yoga, stretching) have nothing to unfold, so the whole row checks.
struct MuscleEntryRowView: View {
    var entry: MuscleEntry
    var isExpanded: Bool = false
    /// Tip anchors: ContentView marks exactly one row per tip (first row overall /
    /// first strength row) so the popovers don't repeat on every row.
    var showsCheckTip: Bool = false
    var showsWeightTip: Bool = false
    var onTap: (MuscleEntry) -> Void
    var onToggleExpanded: (MuscleEntry) -> Void = { _ in }

    private let checkTip = CheckActivityTip()
    private let weightTip = LogWeightTip()

    /// Groups whose metric logs something unfold into their exercises.
    private var canExpand: Bool { entry.metric != .none }

    var body: some View {
        HStack(spacing: 0) {
            if showsCheckTip {
                checkZone.popoverTip(checkTip)
            } else {
                checkZone
            }

            if canExpand {
                if showsWeightTip {
                    expandZone.popoverTip(weightTip)
                } else {
                    expandZone
                }
            }
        }
        .sensoryFeedback(.success, trigger: entry.isChecked) { _, isChecked in isChecked }
    }

    // `.plain` style is required: without it, a Button inside a List row makes the ENTIRE
    // row its tap target, so the two zones would collapse into one.
    private var checkZone: some View {
        Button {
            onTap(entry)
        } label: {
            HStack {
                // Icon in a soft tinted tile (Settings/Things-style) — adds depth and reads
                // as designed rather than a flat coloured glyph. Ready to colour per category.
                Image(systemName: entry.icon)
                    .font(.appSubheadline)
                    .foregroundStyle(Color.brand)
                    .frame(width: 32, height: 32)
                    .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.trailing, 4)
                Text(entry.name)
                    .lineLimit(1)
                    .foregroundStyle(entry.isChecked ? Color.textSecondary : Color.textPrimary)
                    // Drawn instead of `.strikethrough` so the stroke can animate across the name.
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.brand)
                            .frame(height: 2)
                            .scaleEffect(x: entry.isChecked ? 1 : 0, anchor: .leading)
                            .animation(.easeOut(duration: 0.25), value: entry.isChecked)
                    }
                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The stroke is visual only: VoiceOver needs the state spelled out.
        .accessibilityLabel(Text(entry.name))
        .accessibilityValue(Text(entry.isChecked ? "row_state_done" : "row_state_pending"))
        .accessibilityAddTraits(entry.isChecked ? .isSelected : [])
        .accessibilityIdentifier("row.check.\(entry.name)")
    }

    private var expandZone: some View {
        Button {
            onToggleExpanded(entry)
        } label: {
            HStack(spacing: 8) {
                if let memory {
                    Text(memory.text)
                        .font(.appCaption)
                        .foregroundStyle(memory.isOverdue ? Color.streakText : Color.textSecondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .animation(.easeInOut(duration: 0.2), value: isExpanded)
            }
            .padding(.leading, 12)
            .frame(minWidth: 44, minHeight: 32, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(String(format: NSLocalizedString("row_show_exercises", comment: ""), entry.name)))
        .accessibilityValue(Text(memory?.text ?? ""))
        .accessibilityIdentifier("row.expand.\(entry.name)")
    }

    /// What the row remembers for the user: the last value, or — once the group has gone
    /// more than a week untrained — how long it has been, highlighted.
    private var memory: (text: String, isOverdue: Bool)? {
        if !entry.isChecked, entry.isOverdue(), let days = entry.daysSinceLastSession() {
            return (String(format: NSLocalizedString("row_days_ago", comment: ""), days), true)
        }
        return entry.exercisesSummary.map { ($0, false) }
    }
}
