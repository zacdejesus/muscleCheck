import SwiftUI
import SwiftData

struct HistoryView: View {
  let entries: [MuscleEntry]
  let actions: DayLogActions
  @StateObject private var viewModel: HistoryViewModel
  @State private var editingDay: EditedDay?

  /// `Date` isn't `Identifiable`; the sheet needs an item.
  private struct EditedDay: Identifiable {
    let date: Date
    var id: Date { date }
  }

  init(entries: [MuscleEntry], actions: DayLogActions = .none) {
    self.entries = entries
    self.actions = actions
    _viewModel = StateObject(wrappedValue: HistoryViewModel.create(with: entries))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        // Month summary caption (per-month trained-day count — not shown in Stats/Streak)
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
        .padding()
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        .padding(.horizontal)

        // Selected week, day by day
        WeekDetailSection(days: viewModel.weekBreakdown) { day in
          editingDay = EditedDay(date: day)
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
    .onChange(of: entries) { _, newEntries in
      viewModel.entries = newEntries
    }
  }
}
