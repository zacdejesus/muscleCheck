//
//  MuscleCheckApp.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 17/05/2025.
//

import SwiftUI
import SwiftData
import Firebase
import TipKit

@main
struct MuscleCheckApp: App {
  
  @StateObject private var storeManager = StoreManager.shared
  @StateObject private var settingsViewModel = SettingsViewModel()
  
  init() {
    setNavalBarAppearance()

    // UI-test hook: forces the first-run experience on an already-installed build
    // (persisted flags would otherwise skip onboarding on every run after the first).
    if UserDefaults.standard.bool(forKey: "resetOnboarding") {
      UserDefaults.standard.removeObject(forKey: "hasCompletedOnboarding")
      UserDefaults.standard.removeObject(forKey: "defaultEntriesCreated")
      try? Tips.resetDatastore()
    }

    // Before the first body evaluation, so pre-onboarding users never see the
    // welcome cover flash.
    UserDefaultsManager.shared.migrateOnboardingFlagIfNeeded()

    FirebaseApp.configure()

    // Ahora sí hay SDK: si el arranque anterior tuvo que borrar el store por un schema
    // que no abría, se reporta como non-fatal. Es la única señal de que alguien perdió
    // sus datos por una migración.
    reportStoreFallbacksIfNeeded()
    StoreManager.shared.configure()
    MuscleCheckShortcuts.updateAppShortcutParameters()

    // UI tests pass -uiTesting (arguments domain): unconfigured TipKit never shows
    // tips, so popovers can't sit on top of the rows the tests need to tap.
    if !UserDefaults.standard.bool(forKey: "uiTesting") {
      try? Tips.configure()
    }
  }
  
  /// The container factory runs before Firebase exists, so it leaves notes in
  /// UserDefaults and they are reported here as non-fatals. A store moved aside is the
  /// only signal that someone lost (recoverable) data to a migration; a CloudKit fallback means the store
  /// opened but this launch isn't backing up.
  private func reportStoreFallbacksIfNeeded() {
    let defaults = UserDefaults.standard
    let notes = [
      (AppSchema.storeMovedAsideReasonKey, 1, "Store moved aside, could not be opened", "store_wipe"),
      (AppSchema.cloudKitFallbackReasonKey, 2, "CloudKit mirroring unavailable, opened local-only", "store_cloudkit_fallback"),
    ]
    for (key, code, summary, operation) in notes {
      guard let reason = defaults.string(forKey: key) else { continue }
      defaults.removeObject(forKey: key)
      CrashDiagnostics.record(
        NSError(domain: "MuscleCheckStore", code: code,
                userInfo: [NSLocalizedDescriptionKey: "\(summary): \(reason)"]),
        operation: operation
      )
    }
  }

  private func setNavalBarAppearance() {
    let appearance = UINavigationBarAppearance()
    // iOS 26's Liquid Glass nav bar suppresses the large title on pushed screens
    // when scrollEdgeAppearance is opaque (see HistoryView). Use the default glass
    // background there so large titles render; keep the opaque look on iOS < 26.
    if #available(iOS 26.0, *) {
      appearance.configureWithDefaultBackground()
    } else {
      appearance.configureWithOpaqueBackground()
    }
    // Titles use the label colour, not the brand. Brand stays on actions (back button,
    // bar buttons, tint) so it reads as "tappable", not as decoration on every screen.
    appearance.titleTextAttributes = [.foregroundColor: UIColor.label]
    appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.label]
    appearance.backButtonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(Color.brand)]
    appearance.setBackIndicatorImage(UIImage(systemName: "chevron.backward")?.withTintColor(UIColor(Color.brand), renderingMode: .alwaysOriginal), transitionMaskImage: UIImage(systemName: "chevron.backward"))
    
    UINavigationBar.appearance().standardAppearance = appearance
    UINavigationBar.appearance().scrollEdgeAppearance = appearance
    UINavigationBar.appearance().compactAppearance = appearance
    UINavigationBar.appearance().tintColor = UIColor(Color.brand)
  }
  
  /// Shared with the App Intents actor; see `AppSchema.openContainer` for the
  /// CloudKit mirror and the fallback ladder.
  var sharedModelContainer: ModelContainer = {
    do {
      return try AppSchema.sharedContainer(recoveringIncompatibleStore: true)
    } catch {
      fatalError("Could not open the SwiftData store: \(error)")
    }
  }()

  var body: some Scene {
    WindowGroup {
        ContentView(context: sharedModelContainer.mainContext)
        .environmentObject(storeManager)
        .environmentObject(settingsViewModel)
        .preferredColorScheme(settingsViewModel.colorScheme)
    }
    .modelContainer(sharedModelContainer)
  }
}
