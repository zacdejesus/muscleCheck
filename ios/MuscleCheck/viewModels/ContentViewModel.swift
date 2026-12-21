//
//  ContentViewModel.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 18/05/2025.
//

import Foundation
import SwiftData
import CoreData
import UIKit
import HealthKit
import TipKit

@MainActor
final class ContentViewModel: ObservableObject {
  
  let context: ModelContextProtocol
  private(set) var entries: [MuscleEntry] = []
  let muscleEntryManager: MuscleEntryManager
  private let analytics: any AnalyticsTracking
  private let appVersion: String

  /// Última vez que la app pasó a primer plano. `activity_checked` la usa para medir la
  /// promesa del tagline: registrar en 2 segundos.
  private var openedAt: Date?

  /// El pedido de reseña necesita el environment de la vista; el view model solo decide.
  @Published private(set) var reviewRequestPending = false

  func setup(context: ModelContextProtocol, entries: [MuscleEntry]) async {
    self.entries = entries

    // One-time persist of the lazily-derived metric for pre-metric entries. A
    // failure is NOT fatal (entries keep metricRaw == "" and the backfill retries
    // on the next launch), but it must not pass silently: custom-category entries
    // can't self-heal through the getter fallback (built-in-only), so a swallowed
    // error here would leave them rendered as check-only.
    do {
      try muscleEntryManager.backfillMetricTypes()
    } catch {
      assertionFailure("Metric backfill failed (will retry next launch): \(error)")
    }
      
      insertDefaultMuscleEntries()
      importLegacyPhotos()
      observeRemoteChanges()
      donateWeeklyResetTipIfWeekChanged()
      
      updateCurrentEntries()
  }

  // MARK: - iCloud sync

  private var remoteChangeObserver: (any NSObjectProtocol)?
  private var pendingSync: Task<Void, Never>?

  /// Whether merging may delete rows right now. A sheet (day log, exercise editor,
  /// onboarding…) can hold a group the merge would delete, and SwiftData traps on
  /// the next read of a deleted model, so the merge waits while anything is presented.
  var canMergeDuplicates: () -> Bool = { !ContentViewModel.isPresentingModal() }

  static func isPresentingModal() -> Bool {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .contains { $0.rootViewController?.presentedViewController != nil }
  }

  /// Refreshes what the home derives from the store (widget snapshot, streak inputs)
  /// and folds the duplicates iCloud sync can create (see `DuplicateMerger`). Called
  /// on every return to the foreground (which includes launch) and after each burst of
  /// iCloud imports, debounced so a burst is handled once, on the complete data set.
  /// If a sheet is up, the merge retries a few seconds later instead.
  func scheduleSyncRefresh(after delay: Duration = .seconds(2)) {
    pendingSync?.cancel()
    pendingSync = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let self else { return }
      self.updateCurrentEntries()
      if self.canMergeDuplicates() {
        self.mergeSyncDuplicates()
      } else {
        self.scheduleSyncRefresh(after: .seconds(5))
      }
    }
  }

  /// A failure is reported and retried on the next trigger; nothing is lost by
  /// leaving a duplicate in place for a while.
  func mergeSyncDuplicates() {
    do {
      if try DuplicateMerger.mergeDuplicates(in: context).total > 0 {
        updateCurrentEntries()
      }
    } catch {
      CrashDiagnostics.record(error, operation: "merge_sync_duplicates")
    }
  }

  /// Copies pre-iCloud photo files into their records, off the launch path and in
  /// batches. Each launch only costs one identifier fetch once everything is in.
  private func importLegacyPhotos() {
    guard let container = (context as? ModelContext)?.container else { return }
    Task {
      do {
        try await ProgressPhotoManager.importLegacyFiles(into: container)
      } catch {
        CrashDiagnostics.record(error, operation: "import_legacy_photos")
      }
    }
  }

  private func observeRemoteChanges() {
    guard remoteChangeObserver == nil else { return }
    remoteChangeObserver = NotificationCenter.default.addObserver(
      forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.scheduleSyncRefresh() }
    }
  }
    
    init(context: ModelContextProtocol,
         analytics: any AnalyticsTracking = AnalyticsService.shared,
         appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") {
        self.context = context
        self.muscleEntryManager = .init(context: context)
        self.analytics = analytics
        self.appVersion = appVersion
    }
    
    /// The weekly list clears itself now (the check derives from the week's sessions),
  /// so there is no reset step left to hook the tip onto. What the tip teaches is the
  /// MOMENT the user first sees their checkmarks gone — the first launch of a new week
  /// after a week in which they actually trained.
  ///
  /// The week is remembered as a `Date` (its Monday), not as a week/year int pair: one
  /// value that can't disagree with itself, and no week numbering to get wrong when a
  /// week straddles New Year.
  private func donateWeeklyResetTipIfWeekChanged() {
    guard let thisWeek = Date().startOfWeek() else { return }

    let lastSeen = UserDefaultsManager.shared.lastSeenWeekStart
    UserDefaultsManager.shared.lastSeenWeekStart = thisWeek

    // First launch ever, or same week: nothing was cleared. `<` rather than `!=` so a
    // clock moved backwards can't fake a reset.
    guard let lastSeen, lastSeen < thisWeek else { return }

    // Only teach it when there were checks to lose: someone who trained nothing last
    // week sees no change, and the tip would explain something that didn't happen.
    guard entries.contains(where: { $0.isTrained(inWeekOf: lastSeen) }) else { return }

    Task { await WeeklyResetTip.didResetWeek.donate() }
  }

  /// Category grouping as a PURE function of the entries handed in.
  ///
  /// This used to be state: the view model kept the grouped array and the view rendered
  /// from it, in parallel with ContentView's own `@Query`. That copy is what crashed the
  /// app — a row deleted through another path (`AddExerciseView.unadd`) stayed in the
  /// published array, the home re-rendered before anything refreshed it, and reading a
  /// persisted property on that dead reference trapped inside SwiftData. Derived in the
  /// body from `@Query`, the list can't be older than the store.
  static func group(_ entries: [MuscleEntry]) -> [(category: String, entries: [MuscleEntry])] {
      Dictionary(grouping: entries) { $0.category }
          .sorted { lhs, rhs in
              // Built-ins keep their declared order; custom categories (no enum match)
              // share the trailing bucket, so break ties on the key for a STABLE order
              // — Swift's sort isn't stable, and without this several customs jittered.
              let lOrder = ActivityCategory(rawValue: lhs.key)?.sortOrder ?? 99
              let rOrder = ActivityCategory(rawValue: rhs.key)?.sortOrder ?? 99
              if lOrder != rOrder { return lOrder < rOrder }
              return lhs.key < rhs.key
          }
          .map { (category: $0.key, entries: $0.value) }
  }

  /// Narrowest window that still fits the list and Statistics side by side at 50/50.
  /// iPhone Duo open in landscape is ~950pt wide; open in portrait (~670pt) stays single-column.
  static let statsPanelMinWidth: CGFloat = 800

  /// Whether the home shows Statistics as a second column beside the list.
  ///
  /// Only for a wide landscape window — iPhone Duo open like a book, where the fold falls
  /// between the two halves. Keyed off the window's size and size class, never the device
  /// orientation: the inner display ignores the app's portrait lock, and the same rule
  /// holds for a split-screen window or an iPad.
  static func showsStatsPanel(windowSize: CGSize, isRegularWidth: Bool) -> Bool {
    isRegularWidth
      && windowSize.width > windowSize.height
      && windowSize.width >= statsPanelMinWidth
  }

  /// Everything the home DERIVES from the entries but doesn't render: the widget
  /// snapshot, the streak inputs and the crash-report context. The list itself is not
  /// here any more — the view reads it from `@Query`.
  func updateCurrentEntries() {
      do {
          entries = try muscleEntryManager.fetchAllEntries()

          // Attached to any crash report from here on: a stack trace on the home list
          // is much easier to read knowing how many rows and sections were on screen.
          CrashDiagnostics.setHomeState(entries: entries.count,
                                        sections: Self.group(entries).count)

          let sharedEntries = entries.map { SharedMuscleEntry(name: $0.name, isChecked: $0.isChecked, icon: $0.icon) }
          let currentStreak = StreakCalculator.currentStreak(from: entries)
          let maxStreak = StreakCalculator.maxStreak(from: entries)
          Task.detached {
              WidgetBridge.publish(entries: sharedEntries, currentStreak: currentStreak, maxStreak: maxStreak)
          }
      } catch {
          assertionFailure("Failed to fetch entries: \(error)")
      }
  }
  
  func insertDefaultMuscleEntries() {

    // The initial seed is chosen in onboarding now; this stays only as a safety net
    // for the odd state "onboarded but never seeded" (e.g. pre-onboarding installs
    // whose defaults survived a store wipe).
    guard UserDefaultsManager.shared.hasCompletedOnboarding else { return }
    guard !UserDefaultsManager.shared.defaultEntriesCreated else { return }
    
    let defaultGroups = [
      NSLocalizedString("group_chest", comment: ""),
      NSLocalizedString("group_back", comment: ""),
      NSLocalizedString("group_legs", comment: ""),
      NSLocalizedString("group_shoulders", comment: ""),
      NSLocalizedString("group_biceps", comment: ""),
      NSLocalizedString("group_triceps", comment: ""),
      NSLocalizedString("group_abdomen", comment: "")
    ]
    
    for group in defaultGroups {
      let entry = MuscleEntry(name: group)
      context.insert(entry)
    }
    
    UserDefaultsManager.shared.defaultEntriesCreated = true
    do {
      try context.save()
    } catch  {
      assertionFailure("Failed to save context after resetting entries: \(error)")
    }
  }
  
  /// Saves today's session (whatever fields the entry's metric captures).
  /// Premise: "if I log something today, I trained today", so this also marks the entry as
  /// checked for the current week. Values arrive in canonical storage units (kg/s/m).
  func saveSession(_ input: SessionInput, for entry: MuscleEntry) {
    entry.setTodaySession(
      weight: input.weightKg,
      sets: input.sets,
      reps: input.reps,
      durationSeconds: input.durationSeconds,
      distanceMeters: input.distanceMeters
    )
    do {
      try context.save()
    } catch {
      assertionFailure("Failed to save session: \(error)")
    }
    updateCurrentEntries()
  }

  // MARK: - Exercises (Fase 2)

  /// Logs today's values for one exercise inside a group. `MuscleEntry.logExercise`
  /// also marks the group trained today, so the check/streak/stats keep working.
  func logExercise(_ exercise: Exercise, _ input: SessionInput, in group: MuscleEntry, on day: Date = Date()) {
    let date = Self.logDate(for: day)
    let wasTrained = group.isTrained(inWeekOf: date)
    group.logExercise(id: exercise.id, input: input, date: date)
    persist("Failed to log exercise")
    if !wasTrained { didRegisterTraining(group, source: .app) }
  }

  /// Creates an exercise. An optional first value (entered in the add form) is logged
  /// as today's session, the same as logging it from the row, so it also marks the group trained.
  func addExercise(name: String, metric: MetricType, icon: String, initial: SessionInput? = nil, to group: MuscleEntry) {
    let ex = group.addExercise(name: name, metric: metric, icon: icon)
    if let initial {
      logExercise(ex, initial, in: group)
    } else {
      persist("Failed to add exercise")
    }
  }

  func updateExercise(_ exercise: Exercise, name: String, metric: MetricType, icon: String, in group: MuscleEntry) {
    group.updateExercise(id: exercise.id, name: name, metric: metric, icon: icon)
    persist("Failed to update exercise")
  }

  // MARK: - History edits (any past day)

  /// Marks a group without exercises trained on `day`, or logs its value when its metric has one.
  func logGroup(_ group: MuscleEntry, _ input: SessionInput?, on day: Date) {
    let date = Self.logDate(for: day)
    let wasTrained = group.isTrained(inWeekOf: date)
    if let input { group.setSession(on: date, input: input) } else { group.markTrained(on: date) }
    persist("Failed to log group")
    if !wasTrained { didRegisterTraining(group, source: .app) }
  }

  func deleteExerciseLog(_ exercise: Exercise, in group: MuscleEntry, on day: Date) {
    group.deleteExerciseLog(id: exercise.id, on: day)
    persist("Failed to delete exercise log")
  }

  func unmarkGroup(_ group: MuscleEntry, on day: Date) {
    group.unmarkTrained(on: day)
    persist("Failed to unmark group")
  }

  /// Today keeps the current time; a past day is stored at noon, so no time zone shift
  /// can move it onto the next or previous day.
  nonisolated static func logDate(for day: Date, now: Date = Date()) -> Date {
    let cal = Date.appCalendar
    if cal.isDate(day, inSameDayAs: now) { return now }
    return cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
  }

  func deleteExercise(_ exercise: Exercise, from group: MuscleEntry) {
    group.deleteExercise(id: exercise.id)
    persist("Failed to delete exercise")
  }

  // MARK: - Routine scan

  /// Loads the reviewed drafts of a scanned routine. New groups go through
  /// `MuscleEntryManager.addEntry` — the add screen's validation — as gym + strength, so
  /// their exercises open in the group detail. Returns nil if the store write failed,
  /// so the sheet can tell the user instead of showing a success that didn't happen.
  func importScannedRoutine(_ drafts: [ScannedExerciseDraft], groups: [MuscleEntry]) -> RoutineImport.Result? {
    do {
      let result = try RoutineImport.apply(drafts, groups: groups) { name in
        try muscleEntryManager.addEntry(
          name: name,
          category: ActivityCategory.gym.rawValue,
          icon: ActivityCategory.gym.defaultIcon,
          metric: .strength
        )
      }
      try context.save()
      updateCurrentEntries()
      return result
    } catch {
      return nil
    }
  }

  private func persist(_ message: String) {
    do {
      try self.context.save()
    } catch {
      assertionFailure("\(message): \(error)")
    }
    updateCurrentEntries()
  }

  func toggleActivity(for entry: MuscleEntry) {
    let today = Date()
    // Read the derived state BEFORE mutating: the answer changes with the sessions.
    let wasTrained = entry.isTrained(inWeekOf: today)
    if wasTrained {
      // Un-checking means "I did not train this this week", so the whole week goes.
      // Dropping only today's session would leave the check ON whenever an earlier
      // day of the same week still had one — the tap would look like a no-op.
      entry.removeSessions(inWeekOf: today)
    } else {
        entry.addSession(today)
        // First-ever check completes the "how to check" lesson; checking a strength
        // entry makes the weight-log tip eligible (the tip copy is weight-worded).
        CheckActivityTip().invalidate(reason: .actionPerformed)
        if entry.metric == .strength {
          Task { await LogWeightTip.didCheckGymActivity.donate() }
        }
    }
    do {
      try context.save()
    } catch  {
      assertionFailure("Failed to save context after resetting entries: \(error)")
    }
    updateCurrentEntries()
    if !wasTrained { didRegisterTraining(entry, source: .app) }
  }

  func deleteEntries(at offsets: IndexSet) {
    for index in offsets {
      guard let entry = entries[safe: index] else { return  }
      context.delete(entry)
    }
    try? context.save()
  }
  
  func deleteEntries(from sectionEntries: [MuscleEntry], at offsets: IndexSet) {
    CrashDiagnostics.log("deleteEntries: \(offsets.count) of \(sectionEntries.count) in section")
    for index in offsets {
      guard let entry = sectionEntries[safe: index] else { return }
      context.delete(entry)
    }
    try? context.save()
    updateCurrentEntries()
  }
  
  /// Logs a HealthKit workout against the user-chosen entries. HealthKit only knows the
  /// activity type (e.g. "strength training"), not which muscles — so the caller picks the
  /// targets. If `targets` is empty (the category has no entries yet) a generic entry is
  /// created from the workout as a fallback.
  func logHealthKitWorkout(_ workout: HKWorkout, to targets: [MuscleEntry]) {
    let manager = muscleEntryManager

    let workoutDate = workout.startDate
    var newlyTrained: [MuscleEntry] = []

    do {
      var entriesToLog = targets
      if entriesToLog.isEmpty {
        let category = HealthKitManager.mapToCategory(workout.workoutActivityType)
        let name = HealthKitManager.suggestedName(for: workout)
        let icon = HealthKitManager.iconForWorkout(workout)
        try manager.addEntry(name: name, category: category.rawValue, icon: icon)
        guard let created = try manager.fetchAllEntries()
          .first(where: { $0.name == name && $0.category == category.rawValue }) else { return }
        entriesToLog = [created]
      }

      for target in entriesToLog {
        // The session is the check: if the workout falls in the current week, the
        // entry reads as checked on its own (that `if` WAS the derivation, by hand).
        let wasTrained = target.isTrained(inWeekOf: workoutDate)
        target.addSession(workoutDate)
        try manager.update(target)
        if !wasTrained { newlyTrained.append(target) }
      }
    } catch {
      return
    }

    updateCurrentEntries()
    newlyTrained.forEach { didRegisterTraining($0, source: .healthkit) }
  }

  // MARK: - Analytics & review

  /// La app volvió a primer plano: arranca el reloj de `seconds_since_open`.
  func markAppOpened(at date: Date = Date()) {
    openedAt = date
  }

  func trackAddStarted(from source: AnalyticsEvent.AddSource) {
    analytics.track(.exerciseAddStarted(source: source))
  }

  /// Un grupo pasó a "entrenado esta semana": el momento de éxito del producto. Se mide,
  /// y si ya hay hábito es cuando tiene sentido pedir la reseña.
  private func didRegisterTraining(_ entry: MuscleEntry, source: AnalyticsEvent.CheckSource) {
    let seconds = source == .app ? openedAt.map { max(0, Int(Date().timeIntervalSince($0))) } : nil
    analytics.track(.activityChecked(category: entry.category, metric: entry.metric,
                                     source: source, secondsSinceOpen: seconds))
    evaluateReviewPrompt()
  }

  private func evaluateReviewPrompt() {
    let defaults = UserDefaultsManager.shared
    guard !reviewRequestPending,
          ReviewPromptPolicy.shouldRequest(
            currentStreak: StreakCalculator.currentStreak(from: entries),
            lastRequestDate: defaults.lastReviewRequestDate,
            lastRequestVersion: defaults.lastReviewRequestVersion,
            currentVersion: appVersion
          ) else { return }
    reviewRequestPending = true
  }

  /// La vista ya se lo pidió al sistema. Se anota aunque iOS decida no mostrarlo: no hay
  /// forma de saberlo, y volver a pedir en cada check sería peor.
  func didRequestReview(at date: Date = Date()) {
    UserDefaultsManager.shared.lastReviewRequestDate = date
    UserDefaultsManager.shared.lastReviewRequestVersion = appVersion
    reviewRequestPending = false
  }
}
