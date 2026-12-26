//
//  HistoryReportPageView.swift
//  MuscleCheck
//
//  One printed page of the History PDF. Fixed size and fixed type sizes: a PDF is
//  paper, so it ignores Dynamic Type and dark mode, and it has no scroll views
//  (ImageRenderer doesn't draw lazy or scrolling content).
//

import SwiftUI

enum HistoryReportPage: Equatable {
    /// Header, range totals and "What you train most".
    case overview
    /// A slice of the week-by-week table.
    case weeks(Range<Int>)
}

enum HistoryReportLayout {
    /// US Letter in points. It also prints on A4 with a slightly larger bottom margin.
    static let pageSize = CGSize(width: 612, height: 792)
    static let margin: CGFloat = 40
    static let weeksPerPage = 16
    /// Bars beyond this don't fit the overview page; the table lists every group anyway.
    static let maxChartBars = 10

    /// The overview, then as many table pages as the range needs. A range with nothing
    /// logged is a single page that says so.
    static func pages(for report: HistoryReport) -> [HistoryReportPage] {
        guard report.hasTrainingData else { return [.overview] }
        let count = report.weeks.count
        return [.overview] + stride(from: 0, to: count, by: weeksPerPage).map {
            .weeks($0 ..< min($0 + weeksPerPage, count))
        }
    }
}

struct HistoryReportPageView: View {
    let report: HistoryReport
    let page: HistoryReportPage
    let number: Int
    let total: Int
    let generatedOn: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            switch page {
            case .overview: overview
            case .weeks(let range): weekTable(range)
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(HistoryReportLayout.margin)
        .frame(
            width: HistoryReportLayout.pageSize.width,
            height: HistoryReportLayout.pageSize.height,
            alignment: .topLeading
        )
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }

    // MARK: - Header and footer

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "MuscleCheck")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.brand)
            Text("report_title")
                .font(.system(size: page == .overview ? 24 : 16, weight: .bold))
            Text(verbatim: Self.rangeText(report))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            Text("report_generated \(generatedOn.formatted(date: .long, time: .omitted))")
            Spacer()
            Text("report_page \(number) \(total)")
        }
        .font(.system(size: 9))
        .foregroundStyle(.secondary)
    }

    static func rangeText(_ report: HistoryReport) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year()
        return "\(report.firstDay.formatted(style)) – \(report.lastDay.formatted(style))"
    }

    // MARK: - Overview

    @ViewBuilder
    private var overview: some View {
        HStack(spacing: 12) {
            summaryBox("report_days_trained", value: report.daysTrained.formatted())
            summaryBox("report_weeks", value: report.weekCount.formatted())
            summaryBox("stats_avg_per_week",
                       value: report.averageDaysPerWeek.formatted(.number.precision(.fractionLength(1))))
        }

        if report.hasTrainingData {
            let bars = Array(report.muscleFrequency.prefix(HistoryReportLayout.maxChartBars))
            VStack(alignment: .leading, spacing: 12) {
                Text("history_most_trained_title")
                    .font(.system(size: 14, weight: .semibold))
                // Same reason as MuscleFrequencyChart: the chart's axis can't be trusted to
                // keep each name next to its bar.
                VStack(spacing: 0) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 8) {
                            Text(verbatim: item.muscle)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .frame(width: 90, alignment: .leading)
                            FrequencyBar(count: item.count, maxCount: bars.map(\.count).max() ?? 0)
                                .frame(height: 8)
                            Text(item.count, format: .number)
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .frame(width: 28, alignment: .trailing)
                        }
                        .frame(height: 28)
                    }
                }
            }
            .reportBox()
        } else {
            Text("report_no_training")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private func summaryBox(_ titleKey: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titleKey)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.brand)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .reportBox()
    }

    // MARK: - Week table

    private func weekTable(_ range: Range<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("report_weekly_title")
                .font(.system(size: 14, weight: .semibold))
                .padding(.bottom, 10)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("report_column_week").frame(width: 110, alignment: .leading)
                Text("report_column_days").frame(width: 40, alignment: .trailing)
                Text("report_column_groups").frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            Divider()
            ForEach(Array(report.weeks[range].enumerated()), id: \.offset) { _, week in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: week.start.formatted(.dateTime.day().month(.abbreviated).year()))
                        .frame(width: 110, alignment: .leading)
                    Text(verbatim: week.daysTrained.formatted())
                        .fontWeight(.semibold)
                        .foregroundStyle(week.daysTrained > 0 ? Color.brand : .secondary)
                        .frame(width: 40, alignment: .trailing)
                    Text(verbatim: week.groups.isEmpty ? "—" : week.groups.formatted(.list(type: .and, width: .narrow)))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 11))
                .frame(minHeight: 30)
                Divider()
            }
        }
    }
}

private extension View {
    /// A thin outlined box: shadows and tinted fills print poorly.
    func reportBox() -> some View {
        padding(12)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black.opacity(0.12)))
    }
}
