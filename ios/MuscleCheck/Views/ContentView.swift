//
//  ContentView.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 17/05/2025.
//
import SwiftUI
import SwiftData
import HealthKit
import TipKit
import StoreKit

struct ContentView: View {
  
    @StateObject private var viewModel: ContentViewModel
  @StateObject private var streakViewModel = StreakViewModel()
  @StateObject private var coach = RoutineCoachViewModel()
  @ObservedObject private var healthKitManager = HealthKitManager.shared
  @EnvironmentObject var storeManager: StoreManager
  @EnvironmentObject var settingsViewModel: SettingsViewModel
  private let context: ModelContextProtocol
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.requestReview) private var requestReview
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  // Same key UserDefaultsManager owns; @AppStorage so the cover dismisses reactively
  // when OnboardingViewModel flips the flag.
  @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false

  @State private var showingRoutineModal = false
  @State private var showingAddSheet = false
  @State private var showingSettings = false
  @State private var showingHistory = false
  @State private var showingProgressPhotos = false
  @State private var showingHistoryExport = false
  @State private var showingExportPaywall = false
  @State private var workoutToLog: IdentifiableWorkout?
  @State private var showingRoutineScan = false
  @State private var windowSize: CGSize = .zero
  /// Groups currently unfolded into their exercises. View state only, never persisted.
  @State private var expandedEntries: Set<PersistentIdentifier> = []

  @Query private var entries: [MuscleEntry]
  @Query private var customCategories: [CustomCategory]

    /// Derived in the body from `@Query`, never stored: eso es lo que impide que la home
  /// pinte una fila que el store ya borró (crash de `exercisesSummary`).
  private var groups: [(category: String, entries: [MuscleEntry])] {
    ContentViewModel.group(entries)
  }

  /// The suggested day is offered as a banner above the list, where this device can run it.
  private var showsSuggestion: Bool {
    coach.isAppleIntelligenceAvailable() && !entries.isEmpty
  }

  private var showsScan: Bool {
    RoutineScanSupport.availability != .unavailable
  }

  private func openSuggestion() {
    showingRoutineModal = true
    if coach.routineSuggestion == nil {
      Task { await coach.generateRoutine(from: entries) }
    }
  }

  /// Crossing a group off also unfolds it when it has exercises: the last weights show up
  /// right when they are needed, without adding a step to the check itself.
  private func toggleCheck(_ entry: MuscleEntry) {
    let wasChecked = entry.isChecked
    viewModel.toggleActivity(for: entry)
    if !wasChecked && !entry.exercises.isEmpty {
      withAnimation { _ = expandedEntries.insert(entry.persistentModelID) }
    }
  }

  private func toggleExpanded(_ entry: MuscleEntry) {
    withAnimation {
      if expandedEntries.remove(entry.persistentModelID) == nil {
        expandedEntries.insert(entry.persistentModelID)
      }
    }
  }

  /// Gym groups offered to the routine scan, name-sorted so the review's group menu reads in
  /// a predictable order.
  private var scanGymGroups: [MuscleEntry] {
    entries
      .filter { $0.category == ActivityCategory.gym.rawValue && !$0.isDeleted }
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  init(context: ModelContextProtocol) {
        self.context = context
        _viewModel = StateObject(wrappedValue: ContentViewModel(context: context))
    }
    
  /// History as a second column (iPhone Duo open in landscape); otherwise it's pushed from
  /// the toolbar.
  private var showsHistoryPanel: Bool {
    ContentViewModel.showsHistoryPanel(
      windowSize: windowSize,
      isRegularWidth: horizontalSizeClass == .regular
    )
  }

  var body: some View {
    // Equal halves: on iPhone Duo held like a book the fold becomes the column divider.
    HStack(spacing: 0) {
      home
        .frame(maxWidth: .infinity)
      if showsHistoryPanel {
        Divider()
          .ignoresSafeArea()
        NavigationStack {
          history
        }
        .frame(maxWidth: .infinity)
      }
    }
    // Split the full screen width, not the safe area, so the divider lands on the fold;
    // each column still insets its own content from the side bars and the status bar.
    .ignoresSafeArea(.container, edges: .horizontal)
    .onGeometryChange(for: CGSize.self) { proxy in
      proxy.size
    } action: { newSize in
      windowSize = newSize
    }
    // Unfolding with History pushed would show the same screen twice.
    .onChange(of: showsHistoryPanel) { _, showsPanel in
      if showsPanel { showingHistory = false }
    }
  }

  /// Edits to past days go through the home's view model, same as today's.
  private var history: some View {
    HistoryView(entries: entries, actions: DayLogActions(
      logExercise: { ex, input, group, day in viewModel.logExercise(ex, input, in: group, on: day) },
      logGroup: { group, input, day in viewModel.logGroup(group, input, on: day) },
      deleteExerciseLog: { ex, group, day in viewModel.deleteExerciseLog(ex, in: group, on: day) },
      unmarkGroup: { group, day in viewModel.unmarkGroup(group, on: day) },
      editExercise: { ex, name, metric, icon, group in
        viewModel.updateExercise(ex, name: name, metric: metric, icon: icon, in: group)
      }
    ), onExport: {
      // PDF export is Pro; free users get the paywall, like progress photos.
      if storeManager.isPro { showingHistoryExport = true } else { showingExportPaywall = true }
    })
    .sheet(isPresented: $showingHistoryExport) {
      HistoryExportView(entries: entries)
    }
    .sheet(isPresented: $showingExportPaywall) {
      PaywallView()
        .environmentObject(storeManager)
    }
  }

  private var home: some View {
    NavigationStack {
      VStack(spacing: 0) {
        // Fixed gap below the streak card so it never sticks to the activity list.
        // A flexible Spacer() collapsed to 0 when the list filled the screen (card
        // stuck to the table) and ballooned when the list was short — inconsistent.
        // A constant padding keeps the same separation in every configuration.
        StreakCardView(
          viewModel: streakViewModel,
          weekDone: entries.filter(\.isChecked).count,
          weekTotal: entries.count
        )
        .padding(.bottom, 16)
        if !healthKitManager.unloggedWorkouts.isEmpty && storeManager.isPro {
          HealthKitSuggestionsView(healthKitManager: healthKitManager) { workout in
            selectWorkoutToLog(workout)
          }
          .padding(.top, 4)
        }

        // First time a weekly reset clears the checks, explain the mental model
        // ("fresh list every Monday") right where the checks just disappeared.
        TipView(WeeklyResetTip())
          .padding(.horizontal)

        if showsSuggestion {
          todaySuggestionBanner
        }

        List {
          if entries.isEmpty {
            EmptyStateView {
              viewModel.trackAddStarted(from: .emptyState)
              showingAddSheet = true
            }
          } else if groups.count == 1 {
            // Single category — no section headers for clean look
            let group = groups[0]
            groupRows(group.entries)
          } else {
            // Multiple categories — show section headers
            ForEach(groups, id: \.category) { group in
              Section {
                groupRows(group.entries)
              } header: {
                categoryHeader(group.category)
              }
            }
          }
        }
        .background(Color(.systemGray6))
        // Kill the rubber-band bounce on the activity list entirely (even when it's long
        // enough to scroll). SwiftUI's scrollBounceBehavior has no ".never" — its options
        // still bounce once the content overflows — so we reach the backing UIScrollView
        // and set bounces = false. Scoped to this list via a background probe.
        .background(NoScrollBounce())
        // Bottom actions: "Scan routine" on the left, "Add" on the right.
        // Transparent Liquid Glass bar on iOS 26+ (the list scrolls under it).
        .homeActionBar(
          showsScan: showsScan,
          onScan: { showingRoutineScan = true },
          onAdd: {
            viewModel.trackAddStarted(from: .fab)
            showingAddSheet = true
          }
        )
      }
      .navigationTitle("home_title")
      .tint(Color.brand)
      .navigationBarTitleDisplayMode(.automatic)
      .toolbar {
        // Hidden while History is already on screen as the second column.
        if !showsHistoryPanel {
          ToolbarItem(placement: .navigationBarLeading) {
            // Short label ("Historial"/"History") + smaller font: frees horizontal space so
            // the trailing icons fit before iOS has to collapse any into the overflow.
            // A flag rather than a NavigationLink, so unfolding into two columns can pop it.
            Button("navigation_history_button") {
              showingHistory = true
            }
            .foregroundColor(Color.brand)
            .font(.appSubheadline)
          }
        }
        
        // One toolbar item per action (instead of an HStack crammed into a single
        // ToolbarItem): lets iOS lay them out individually and, when horizontal space is
        // tight (Display Zoom / large Dynamic Type / long leading title), collapse them
        // into a WORKING overflow "···" menu. Each Button uses a Label so the overflow
        // shows a readable, tappable row — icon-only buttons collapse into a dead menu.
        // Color comes from the NavigationStack's .tint.
        // Order matters: iOS collapses the LAST-declared items into the overflow "···"
        // first. Declaring Settings first keeps it visible the longest; Photos is the one
        // that falls into the overflow when space runs out.
        ToolbarItemGroup(placement: .navigationBarTrailing) {
          Button {
            showingSettings = true
          } label: {
            Label("settings_title", systemImage: "gearshape")
          }
          Button {
            showingProgressPhotos = true
          } label: {
            Label("progress_photos_title", systemImage: "camera")
          }
        }

      }
      .navigationDestination(isPresented: $showingHistory) {
        history
      }
      .onAppear {
        Task {
          await viewModel.setup(context: context, entries: entries)
          coach.start()
          streakViewModel.update(with: entries)
          await NotificationManager.shared.checkAuthorizationStatus()
          if UserDefaultsManager.shared.healthKitEnabled {
            await healthKitManager.fetchUnloggedWorkouts(existingEntries: entries)
          }
        }
      }
      .onChange(of: scenePhase, initial: true) { _, newPhase in
        if newPhase == .active {
          viewModel.markAppOpened()
          viewModel.scheduleSyncRefresh()
        }
        if newPhase == .background && UserDefaultsManager.shared.notificationsEnabled {
          Task {
            await NotificationManager.shared.scheduleInactivityReminders(for: entries)
          }
        }
      }
      .onChange(of: entries) { oldEntries, newEntries in
        viewModel.updateCurrentEntries()
        streakViewModel.update(with: newEntries)
      }
      .onChange(of: viewModel.reviewRequestPending) { _, pending in
        guard pending else { return }
        Task {
          // Que el check termine de animarse: el pedido interrumpe, no tiene que tapar el tap.
          try? await Task.sleep(for: .seconds(1.5))
          requestReview()
          viewModel.didRequestReview()
        }
      }
      .sheet(isPresented: $showingAddSheet) {
        AddExerciseView()
      }
      .sheet(isPresented: $showingSettings) {
        NavigationStack {
          SettingsView()
            .environmentObject(storeManager)
            .environmentObject(settingsViewModel)
        }
      }
      .sheet(isPresented: $showingProgressPhotos) {
        NavigationStack {
          ProgressPhotosView()
            .environmentObject(storeManager)
        }
      }
      .sheet(isPresented: $showingRoutineModal) {
        RoutineSuggestionView(viewModel: coach, entries: entries)
      }
      .sheet(isPresented: $showingRoutineScan) {
        RoutineScanView(
          scanner: RoutineScanSupport.makeScanner(),
          gymGroups: scanGymGroups,
          onImport: { drafts in viewModel.importScannedRoutine(drafts, groups: entries) }
        )
      }
      .sheet(item: $workoutToLog) { item in
        HealthKitLogSheet(
          workout: item.workout,
          candidates: candidates(for: item.workout)
        ) { selected in
          viewModel.logHealthKitWorkout(item.workout, to: selected)
          healthKitManager.dismissWorkout(item.workout)
        }
      }
      // First run only: the initial seed is decided inside (category picker).
      // Dismisses itself when OnboardingViewModel flips hasCompletedOnboarding.
      .fullScreenCover(isPresented: Binding(
        get: { !hasCompletedOnboarding },
        set: { hasCompletedOnboarding = !$0 }
      )) {
        OnboardingView()
      }
    }
  }

  /// Rows for both list layouts: each group, followed by its exercises while unfolded.
  /// Deleting is a swipe action per row rather than `.onDelete` on the `ForEach`, because a
  /// group now spans a variable number of rows and offsets would no longer map to entries.
  private func groupRows(_ groupEntries: [MuscleEntry]) -> some View {
    ForEach(groupEntries) { entry in
      let isExpanded = expandedEntries.contains(entry.persistentModelID)
      MuscleEntryRowView(
        entry: entry,
        isExpanded: isExpanded,
        showsCheckTip: entry.persistentModelID == checkTipEntryID,
        showsWeightTip: entry.persistentModelID == weightTipEntryID,
        onTap: toggleCheck,
        onToggleExpanded: toggleExpanded
      )
      .swipeActions(edge: .trailing) {
        Button(role: .destructive) {
          expandedEntries.remove(entry.persistentModelID)
          viewModel.deleteEntries(from: [entry], at: IndexSet(integer: 0))
        } label: {
          Label("Delete", systemImage: "trash")
        }
      }
      if isExpanded {
        GroupExerciseRows(
          entry: entry,
          onLog: { ex, input in viewModel.logExercise(ex, input, in: entry) },
          onAddExercise: { name, metric, icon, initial in
            viewModel.addExercise(name: name, metric: metric, icon: icon, initial: initial, to: entry)
          },
          onEditExercise: { ex, name, metric, icon in
            viewModel.updateExercise(ex, name: name, metric: metric, icon: icon, in: entry)
          },
          onDeleteExercise: { ex in viewModel.deleteExercise(ex, from: entry) }
        )
      }
    }
  }

  /// The coach's banner, the app's star feature. Before a suggestion: the question the user
  /// already has ("What should I train today?") and why to trust the answer (it's built from
  /// their week). After: today's pair and how much is in it.
  private var todaySuggestionBanner: some View {
    Button(action: openSuggestion) {
      HStack(spacing: 12) {
        Image(systemName: "sparkles")
          .font(.title3)
          .foregroundStyle(Color.brand)
        VStack(alignment: .leading, spacing: 2) {
          if let suggestion = coach.routineSuggestion, !suggestion.blocks.isEmpty {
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
      .padding(.vertical, 12)
      .padding(.horizontal, 16)
      .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(.horizontal)
    // Same fixed gap as below the streak card, so the banner never sticks to the list.
    .padding(.bottom, 16)
    .accessibilityIdentifier("home.suggestDay")
  }

  /// First visible row — anchor for the "tap the name to cross it off" tip.
  private var checkTipEntryID: PersistentIdentifier? {
    groups.first?.entries.first?.persistentModelID
  }

  /// First strength-metric row — anchor for the "tap the arrow to log weight" tip.
  private var weightTipEntryID: PersistentIdentifier? {
    groups
      .compactMap { $0.entries.first { $0.metric == .strength } }
      .first?.persistentModelID
  }

  /// Entries in the same category as the workout — the picker's options.
  private func candidates(for workout: HKWorkout) -> [MuscleEntry] {
    let category = HealthKitManager.mapToCategory(workout.workoutActivityType).rawValue
    return entries.filter { $0.category == category }
  }

  private func selectWorkoutToLog(_ workout: HKWorkout) {
    // No entry in this category yet → skip the picker; the VM creates a generic one.
    if candidates(for: workout).isEmpty {
      viewModel.logHealthKitWorkout(workout, to: [])
      healthKitManager.dismissWorkout(workout)
    } else {
      workoutToLog = IdentifiableWorkout(workout: workout)
    }
  }

  private func categoryHeader(_ categoryRaw: String) -> some View {
    // Resolve through CategoryResolver so custom categories show their name + icon —
    // a raw category string here is a custom category's UUID, never a display label.
    let resolved = CategoryResolver.resolve(categoryRaw, custom: customCategories)
    return HStack(spacing: 6) {
      Image(systemName: resolved.icon)
      Text(resolved.displayName)
    }
    .font(.appSubheadline.bold())
    .foregroundColor(Color.brand)
  }
}

/// Wraps an HKWorkout so it can drive `.sheet(item:)` (HKWorkout isn't Identifiable).
struct IdentifiableWorkout: Identifiable {
  let workout: HKWorkout
  var id: UUID { workout.uuid }
}

extension MuscleEntry {
  static func sample(name: String = "Pecho") -> MuscleEntry {
    let entry = MuscleEntry(name: name)
    // The session IS the check now — no flag to set.
    entry.addSession(Date())
    return entry
  }
}


#Preview {
  let container = try! ModelContainer(
    for: AppSchema.schema,
    configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
  )
  
  ContentView(context: container.mainContext)
    .modelContainer(container)
    .environmentObject(StoreManager.shared)
    .environmentObject(SettingsViewModel())
}

extension ModelContext: ModelContextProtocol {

}

/// Disables the rubber-band bounce on the scroll view that backs the attached `List`/
/// `ScrollView`, without disabling scrolling. SwiftUI exposes no native "never bounce"
/// option, so we drop an invisible probe into the hierarchy and locate the UIScrollView.
///
/// We try the responder chain first (tightest scope). SwiftUI sometimes hosts a List's
/// `.background` as a *sibling* of the backing UICollectionView, so the chain misses it —
/// in that case we climb to the nearest ancestor and search its descendants.
private struct NoScrollBounce: UIViewRepresentable {
  func makeUIView(context: Context) -> UIView {
    let probe = UIView()
    probe.isUserInteractionEnabled = false
    DispatchQueue.main.async { [weak probe] in
      guard let probe, let scrollView = probe.enclosingScrollView() else { return }
      scrollView.bounces = false
    }
    return probe
  }

  func updateUIView(_ uiView: UIView, context: Context) {}
}

private extension UIView {
  /// Finds the scroll view backing this view's list: first up the responder chain, then,
  /// failing that, by climbing a couple of ancestors and searching their subtrees.
  func enclosingScrollView() -> UIScrollView? {
    var responder: UIResponder? = self
    while let current = responder {
      if let scrollView = current as? UIScrollView { return scrollView }
      responder = current.next
    }
    var ancestor: UIView? = superview
    for _ in 0..<4 {
      if let found = ancestor?.firstScrollViewInSubtree() { return found }
      ancestor = ancestor?.superview
    }
    return nil
  }

  func firstScrollViewInSubtree() -> UIScrollView? {
    if let scrollView = self as? UIScrollView { return scrollView }
    for subview in subviews {
      if let found = subview.firstScrollViewInSubtree() { return found }
    }
    return nil
  }
}
