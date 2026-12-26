//
//  WeekDetailSection.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 13/06/2026.
//

import SwiftUI

/// The per-day breakdown of the selected week, shown below the calendar. Every day up to
/// today is listed, empty ones as "Rest"; tapping a day opens it for editing.
struct WeekDetailSection: View {
    let days: [DayActivities]
    var onSelectDay: (Date) -> Void = { _ in }

    var body: some View {
        if days.isEmpty {
            ContentUnavailableView(
                LocalizedStringKey("history_week_empty_title"),
                systemImage: "calendar.badge.exclamationmark",
                description: Text("history_week_empty_description")
            )
            .padding(.top, 40)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(days) { day in
                    Button { onSelectDay(day.date) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(Self.dayLabel(day.date))
                                    .font(.appSubheadline.bold())
                                    .foregroundStyle(Color.brand)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.appCaption)
                                    .foregroundStyle(.tertiary)
                            }
                            if day.activities.isEmpty {
                                Text("history_rest")
                                    .font(.appCaption)
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(day.activities) { activity in
                                ActivityDetailRow(activity: activity)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("history.day.\(Self.dayID(day.date))")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
        }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE d")
        return f
    }()

    private static func dayLabel(_ date: Date) -> String {
        dayFormatter.string(from: date).sentenceCased()
    }

    /// "2026-06-10", for UI tests.
    static func dayID(_ date: Date) -> String {
        let c = Date.appCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

// MARK: - Activity row (read-only)

/// Mirror of `MuscleEntryRowView`'s visual: icon + name + that day's logged values per the
/// entry's metric. Editing happens in the day screen (`DayLogView`), not here.
private struct ActivityDetailRow: View {
    let activity: DayActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: activity.entry.icon)
                    .foregroundColor(Color.brand)
                    .frame(width: 24)
                Text(activity.entry.name)
                // Only show the group's own value when there are no exercises to
                // detail (the group session carries no value once exercises exist).
                if activity.exercises.isEmpty, let label = metricLabel {
                    Text(label)
                        .font(.appCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            // Exercises done that day, indented under the group.
            ForEach(activity.exercises) { ex in
                HStack(spacing: 8) {
                    Text(ex.name)
                        .font(.appCaption)
                    if let s = ex.summary {
                        Text(s)
                            .font(.appCaption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.leading, 36)
            }
        }
    }

    /// That day's values formatted for the entry's metric, nil when nothing was logged.
    /// Same formatter as the home row (`MuscleEntry.formattedLastMetric`), so the two
    /// can't drift.
    private var metricLabel: String? {
        SessionFormatting.label(
            metric: activity.entry.metric,
            weightKg: activity.weightKg,
            durationSeconds: activity.durationSeconds,
            distanceMeters: activity.distanceMeters
        )
    }
}

#Preview {
    let cal = Date.appCalendar
    let mon = cal.startOfDay(for: Date())
    let pecho = MuscleEntry(name: "Pecho")
    let triceps = MuscleEntry(name: "Tríceps")
    let yoga = MuscleEntry(name: "Yoga", category: ActivityCategory.yoga.rawValue, icon: ActivityCategory.yoga.defaultIcon)
    WeekDetailSection(days: [
        DayActivities(date: mon, activities: [
            DayActivity(entry: pecho, weightKg: 20),
            DayActivity(entry: triceps, weightKg: nil)
        ]),
        DayActivities(date: cal.date(byAdding: .day, value: 2, to: mon)!, activities: [
            DayActivity(entry: yoga, weightKg: nil)
        ])
    ])
}
