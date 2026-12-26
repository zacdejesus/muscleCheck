//
//  MuscleFrequencyChart.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 21/04/2026.
//

import SwiftUI

/// "What you train most": a ranking, one row per group with its name, its days and a bar.
///
/// Plain rows instead of Swift Charts: the chart's category axis places the names differently
/// across iOS versions (iOS 27.2 drew them half a row above their bar).
struct MuscleFrequencyChart: View {
    let data: [(muscle: String, count: Int)]

    private var maxCount: Int { data.map(\.count).max() ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("history_most_trained_title")
                    .font(.appHeadline)
                    .accessibilityAddTraits(.isHeader)
                // Says once what the numbers count, instead of a unit on every row.
                Text("report_days_trained")
                    .font(.appFootnote)
                    .foregroundStyle(Color.textSecondary)
            }

            ForEach(Array(data.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(item.muscle)
                            .foregroundStyle(Color.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.count, format: .number)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(Color.textPrimary)
                    }
                    .font(.appSubheadline)
                    FrequencyBar(count: item.count, maxCount: maxCount)
                        .frame(height: 6)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A bar filled in proportion to the most trained group. Also used by the PDF report.
struct FrequencyBar: View {
    let count: Int
    let maxCount: Int

    private var fraction: CGFloat {
        maxCount > 0 ? CGFloat(count) / CGFloat(maxCount) : 0
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(Color.brand)
                    .frame(width: proxy.size.width * fraction)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    MuscleFrequencyChart(data: [
        (muscle: "Pecho", count: 12),
        (muscle: "Espalda", count: 10),
        (muscle: "Piernas", count: 8),
        (muscle: "Hombros", count: 6),
        (muscle: "Bíceps", count: 5),
    ])
    .padding()
}
