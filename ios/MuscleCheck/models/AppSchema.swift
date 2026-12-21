//
//  AppSchema.swift
//  MuscleCheck
//
//  Single source of truth for the SwiftData entity set and for the ONE container that
//  opens the app's `default.store`. The main app (MuscleCheckApp) and the App Intents
//  actor (MuscleDataActor) both use `sharedContainer(recoveringIncompatibleStore:)`,
//  so there is one coordinator and one CloudKit mirror per process.
//  Adding a new @Model = add it to `models`, and both pick it up.
//

import Foundation
import CoreData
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
    /// Crashlytics exists. The raw key keeps its old name so a note left by 2.3.0 is
    /// still reported.
    static let storeMovedAsideReasonKey = "lastStoreWipeReason"
    static let cloudKitFallbackReasonKey = "lastCloudKitFallbackReason"
    private static let mergeTiebreaksFilledKey = "mergeTiebreaksFilled"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var opened: ModelContainer?

    /// The app's store, opened once per process and shared by the app and the App
    /// Intents actor: one coordinator, one CloudKit mirror.
    ///
    /// A failure is not cached, so a later caller can try again. Only the foreground
    /// app passes `recoveringIncompatibleStore: true`; an intent running in the
    /// background just throws and leaves recovery to the next app launch.
    static func sharedContainer(recoveringIncompatibleStore: Bool) throws -> ModelContainer {
        lock.lock()
        defer { lock.unlock() }
        if let opened { return opened }
        let container = try openContainer(movesIncompatibleStoreAside: recoveringIncompatibleStore)
        fillMergeTiebreaksOnce(in: container)
        opened = container
        return container
    }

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
    /// 3. Only if `movesIncompatibleStoreAside` and the file is a store this model can
    ///    never open (corrupt, or a migration SwiftData can't infer): rename it and its
    ///    companions to `*.broken-<timestamp>` and start a fresh store. Nothing is
    ///    deleted, so the data can still be recovered by hand or by a later build.
    ///    Any other error (disk full, file protection, I/O) is thrown: it may be
    ///    transient, and a fresh empty store would hide the user's data.
    ///
    /// - Parameters:
    ///   - url: nil = SwiftData's default location (the App Group container, because
    ///     the app has an App Group entitlement). Tests pass a temp file.
    ///   - cloudKitDatabase: tests pass `.none` so a signed test host never syncs.
    static func openContainer(
        url: URL? = nil,
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase = .automatic,
        movesIncompatibleStoreAside: Bool = false,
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

        let openError: any Error
        do {
            return try ModelContainer(for: schema, configurations: [preferred])
        } catch let mirroredError {
            do {
                let container = try ModelContainer(for: schema, configurations: [localOnly])
                defaults.set("\(mirroredError)", forKey: cloudKitFallbackReasonKey)
                return container
            } catch {
                openError = error
            }
        }

        // `preferred.url` is where SwiftData actually put the file: the App Group
        // container, not Application Support (the pre-2.4 wipe deleted the wrong path).
        guard movesIncompatibleStoreAside, storeCanNeverOpen(at: preferred.url, openError: openError) else {
            throw openError
        }
        let stamp = String(Int(Date().timeIntervalSince1970))
        moveStoreAside(at: preferred.url, suffix: ".broken-\(stamp)")
        defaults.set("moved aside as .broken-\(stamp): \(openError)", forKey: storeMovedAsideReasonKey)

        do {
            return try ModelContainer(for: schema, configurations: [preferred])
        } catch {
            do {
                return try ModelContainer(for: schema, configurations: [localOnly])
            } catch {
                defaults.set("second attempt failed: \(error)", forKey: storeMovedAsideReasonKey)
                throw error
            }
        }
    }

    // MARK: - Recovery

    /// Core Data codes that mean "this model will never open this store as is".
    /// The generic `NSMigrationError` is left out: it also covers a migration that ran
    /// out of disk.
    private static let incompatibleModelCodes: Set<Int> = [
        NSPersistentStoreIncompatibleSchemaError,
        NSPersistentStoreIncompatibleVersionHashError,
        NSMigrationMissingSourceModelError,
        NSMigrationMissingMappingModelError,
        NSInferredMappingModelError,
    ]

    /// True only for a store file that is corrupt or that needs a migration Core Data
    /// can't do. Reading the file's metadata separates the two from transient I/O:
    /// a readable store that failed to open failed on the model.
    static func storeCanNeverOpen(at url: URL, openError: any Error) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            _ = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        } catch let error as NSError {
            let sqliteCode = error.userInfo[NSSQLiteErrorDomain] as? Int
            // 26 = SQLITE_NOTADB, 11 = SQLITE_CORRUPT.
            return error.code == NSFileReadCorruptFileError || sqliteCode == 26 || sqliteCode == 11
        }
        return underlyingCocoaCode(of: openError).map(incompatibleModelCodes.contains) ?? false
    }

    /// SwiftData wraps the Core Data error in `SwiftDataError` without exposing it, so
    /// it is read by reflection. If that field ever disappears this returns nil and the
    /// store is left alone (the safe side); ICloudStoreMigrationTests catches it.
    static func underlyingCocoaCode(of error: any Error) -> Int? {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain { return nsError.code }
        for child in Mirror(reflecting: error).children where child.label == "_underlyingCocoaError" {
            if let cocoa = child.value as? CocoaError { return cocoa.code.rawValue }
        }
        return nil
    }

    private static func moveStoreAside(at url: URL, suffix: String) {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        let name = url.lastPathComponent
        // `.default_SUPPORT` holds the external-storage blobs (progress photos).
        let support = ".\(url.deletingPathExtension().lastPathComponent)_SUPPORT"
        for item in [name, name + "-wal", name + "-shm", support] {
            let source = dir.appending(path: item)
            guard fm.fileExists(atPath: source.path) else { continue }
            try? fm.moveItem(at: source, to: dir.appending(path: item + suffix))
        }
    }

    // MARK: - Merge tiebreaks

    /// Gives every row that predates `mergeTiebreak` its own random value, once per
    /// device, right after the store opens and before CloudKit has imported anything.
    /// Doing it only once matters: a row that later arrives from another device with
    /// an empty value must not get a different value on each device.
    private static func fillMergeTiebreaksOnce(in container: ModelContainer, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: mergeTiebreaksFilledKey) else { return }
        do {
            try fillMergeTiebreaks(in: ModelContext(container))
            defaults.set(true, forKey: mergeTiebreaksFilledKey)
        } catch {
            // Retried next launch. Until then those rows are simply never merged.
        }
    }

    @discardableResult
    static func fillMergeTiebreaks(in context: ModelContext) throws -> Int {
        var filled = 0
        for entry in try context.fetch(FetchDescriptor<MuscleEntry>()) where entry.mergeTiebreak.isEmpty {
            entry.mergeTiebreak = UUID().uuidString
            filled += 1
        }
        for category in try context.fetch(FetchDescriptor<CustomCategory>()) where category.mergeTiebreak.isEmpty {
            category.mergeTiebreak = UUID().uuidString
            filled += 1
        }
        for photo in try context.fetch(FetchDescriptor<ProgressPhoto>()) where photo.mergeTiebreak.isEmpty {
            photo.mergeTiebreak = UUID().uuidString
            filled += 1
        }
        if filled > 0 { try context.save() }
        return filled
    }
}
