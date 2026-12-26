import SwiftUI
import SwiftData

struct HistoryView: View {
  let entries: [MuscleEntry]
  let actions: DayLogActions
  /// Shows the export button when set. The caller owns the Pro gate and the sheets,
  /// so History renders the same with or without a StoreManager in the environment.
  let onExport: (() -> Void)?
  @StateObject private var viewModel: HistoryViewModel
  @State private var editingDay: EditedDay?

  /// `Date` isn't `Identifiable`; the sheet needs an item.
  private struct EditedDay: Identifiable {
    let date: Date
    var id: Date { date }
  }

  init(
    entries: [MuscleEntry],
    actions: DayLogActions = .none,
    onExport: (() -> Void)? = nil,
    now: @escaping () -> Date = Date.init
  ) {
    self.entries = entries
    self.actions = actions
    self.onExport = onExport
    _viewModel = StateObject(wrappedValue: HistoryViewModel.create(with: entries, now: now))
  }

  var body: some View {
    let summary = viewModel.summary
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        // All-time summary. It doesn't follow the calendar: the month's own figure is the
        // caption right below, next to the grid it describes. The streak lives on the home.
        if summary.hasTrainingData {
          HistorySummaryCards(
            totalDays: summary.totalDaysTrained,
            averagePerWeek: summary.averageDaysPerWeek
          )
          .padding(.horizontal)
        }

        // Month summary caption (per-month trained-day count, follows the calendar)
        Text("history_month_summary \(viewModel.monthTrainedCount) \(viewModel.monthName)")
          .font(.appSubheadline)
          .foregroundStyle(.secondary)
          .padding(.horizontal)

        // Hero calendar
        MonthCalendarView(
          weeks: viewModel.weeks,
          selectedWeek: viewModel.selectedWeek,
          monthTitle: viewModel.monthTitle,
          intensityByDay: viewModel.intensityByDay,
          selectedDate: viewModel.selectedDate,
          isExpanded: viewModel.isCalendarExpanded,
          // Chevrons step by month when expanded, by week when collapsed.
          onPrev: { withAnimation { viewModel.isCalendarExpanded ? viewModel.goToPreviousMonth() : viewModel.goToPreviousWeek() } },
          onNext: { withAnimation { viewModel.isCalendarExpanded ? viewModel.goToNextMonth() : viewModel.goToNextWeek() } },
          onToggleExpand: { withAnimation { viewModel.toggleCalendarExpanded() } },
          onSelect: { day in withAnimation { viewModel.select(day) } }
        )
        .historyCard()
        .padding(.horizontal)

        // Selected week, day by day
        WeekDetailSection(days: viewModel.weekBreakdown) { day in
          editingDay = EditedDay(date: day)
        }

        // What you train most, all time
        if !summary.muscleFrequency.isEmpty {
          MuscleFrequencyChart(data: summary.muscleFrequency)
            .historyCard()
            .padding(.horizontal)
        }
      }
      .padding(.vertical)
    }
    .background(Color(.systemGroupedBackground))
    .sheet(item: $editingDay) { day in
      DayLogView(date: day.date, entries: entries, actions: actions)
    }
    .navigationTitle("workout_history")
    .navigationBarTitleDisplayMode(.large)
    .toolbar {
      if let onExport {
        ToolbarItem(placement: .primaryAction) {
          Button(action: onExport) {
            Label("history_export_button", systemImage: "square.and.arrow.up")
          }
        }
      }
    }
    .onChange(of: entries) { _, newEntries in
      viewModel.entries = newEntries
    }
  }
}

// MARK: - Summary cards

/// Total days trained and the 8-week average, side by side. They stack at accessibility
/// text sizes so the numbers never truncate.
struct HistorySummaryCards: View {
  let totalDays: Int
  let averagePerWeek: Double
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12))
      : AnyLayout(HStackLayout(spacing: 12))
    layout {
      StatSummaryCard(
        titleKey: "stats_total_days",
        value: totalDays.formatted(),
        icon: "calendar.badge.checkmark"
      )
      StatSummaryCard(
        titleKey: "stats_avg_per_week",
        accessibilityKey: "history_avg_per_week_a11y",
        value: averagePerWeek.formatted(.number.precision(.fractionLength(1))),
        icon: "chart.bar.fill"
      )
    }
  }
}

private struct StatSummaryCard: View {
  let titleKey: LocalizedStringKey
  /// Spoken instead of the title when the short visible label reads badly aloud.
  var accessibilityKey: LocalizedStringKey?
  let value: String
  let icon: String

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 4) {
        Image(systemName: icon)
          .font(.appCaption)
          .foregroundColor(Color.brand)
        Text(titleKey)
          .font(.appCaption)
          .foregroundColor(.secondary)
      }
      Text(value)
        .font(.appTitle.bold())
        .foregroundColor(Color.brand)
        .contentTransition(.numericText())
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .historyCard()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(accessibilityKey ?? titleKey))
    .accessibilityValue(value)
  }
}

extension View {
  /// The raised card History draws its blocks on. The elevated grouped surface keeps it
  /// visible in dark mode, where the plain system background matched the screen's.
  func historyCard() -> some View {
    padding()
      .background(Color.surfaceElevated)
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
  }
}
