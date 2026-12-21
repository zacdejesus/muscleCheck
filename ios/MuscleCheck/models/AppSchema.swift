//
//  AppSchema.swift
//  MuscleCheck
//
//  Single source of truth for the SwiftData entity set and for the ONE container that
//  opens the app's `default.store`. The main app (MuscleCheckApp) and the App Intents
//  actor (MuscleDataActor) both use `sharedContainer`, so there is one coordinator,
//  one CloudKit mirror and one fallback policy per process.
//  Adding a new @Model = add it to `models`, and both pick it up.
//

import Foundation
import SwiftData

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        MuscleEntry.self,
        ProgressPhoto.self,
        CustomCategory.self,
    ]

    static var schema: Schema { Schema(models) }

    /// UserDefaults keys the container factory writes when it had to fall back. It runs
    /// before `FirebaseApp.configure()` (stored-property initializers of the App run
    /// before its `init()` body), so it leaves a note and the app reports it once
    /// Crashlytics exists.
    static let storeWipeReasonKey = "lastStoreWipeReason"
    static let cloudKitFallbackReasonKey = "lastCloudKitFallbackReason"

    /// The app's store, opened once per process. A `Result` rather than a crash so App
    /// Intents can turn a failure into an intent error; the app itself traps on it.
    static let sharedContainer: Result<ModelContainer, any Error> = Result { try openContainer() }

    /// Opens `default.store` mirrored to the user's private CloudKit database.
    ///
    /// `.automatic` (not `.private(id)`) on purpose: it mirrors when the binary carries
    /// the iCloud entitlement and quietly stays local when it doesn't (unsigned CI
    /// builds). With no iCloud account, iCloud restricted or the quota full, the store
    /// still opens and works locally; Core Data retries the mirror later.
    ///
    /// Fallback ladder, each step only if the previous one threw:
    /// 1. Open mirrored.
    /// 2. Open the SAME file local-only. Data intact, sync off for this launch. This is
    ///    what protects existing users if the model ever stops being CloudKit-valid.
    /// 3. Delete the file and start over. Only when the store can't be opened at all
    ///    (a migration SwiftData can't infer). After the first sync this is recoverable:
    ///    the mirror re-imports the user's data into the fresh store.
    ///
    /// - Parameters:
    ///   - url: nil = SwiftData's default location (the App Group container, because
    ///     the app has an App Group entitlement). Tests pass a temp file.
    ///   - cloudKitDatabase: tests pass `.none` so a signed test host never syncs.
    static func openContainer(
        url: URL? = nil,
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase = .automatic,
        defaults: UserDefaults = .standard
    ) throws -> ModelContainer {
        let schema = schema
        func configuration(_ database: ModelConfiguration.CloudKitDatabase) -> ModelConfiguration {
            if let url {
                return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: database)
            }
            return ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: database)
        }
        let preferred = configuration(cloudKitDatabase)
        let localOnly = configuration(.none)

        do {
            return try ModelContainer(for: schema, configurations: [preferred])
        } catch let mirroredError {
            do {
                let container = try ModelContainer(for: schema, configurations: [localOnly])
                defaults.set("\(mirroredError)", forKey: cloudKitFallbackReasonKey)
                return container
            } catch {
                defaults.set("\(error)", forKey: storeWipeReasonKey)
            }
        }

        // `preferred.url` is where SwiftData actually put the file. Deleting a
        // hard-coded Application Support path missed it: the store lives in the App
        // Group container, so the old wipe deleted nothing and the retry failed again.
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: preferred.url.path + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: [preferred])
        } catch {
            do {
                return try ModelContainer(for: schema, configurations: [localOnly])
            } catch {
                defaults.set("second attempt failed: \(error)", forKey: storeWipeReasonKey)
                throw error
            }
        }
    }
}
