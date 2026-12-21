//
//  ICloudStoreMigrationTests.swift
//  MuscleCheckTests
//
//  Turning on iCloud backup changed the models (no `.unique`, every property
//  defaulted, photo bytes in the store). Users on 2.3.0 have a store in the OLD shape,
//  and if it doesn't open the container factory moves it aside. These tests build a real
//  on-disk store with the pre-iCloud models, then open it through the same factory the
//  app uses, and check the data is still there and nothing was wiped.
//

import Testing
import SwiftData
import CoreData
import Foundation
@testable import MuscleCheck

/// The models exactly as they shipped in 2.3.0 (main at f1f585f8), computed
/// properties and helpers left out because they don't reach the store. Nested in an
/// enum so the types don't clash with the app's; SwiftData names entities by the
/// unqualified class name, so these map onto the same tables.
enum PreICloudSchema {
    static let models: [any PersistentModel.Type] = [
        MuscleEntry.self,
        ProgressPhoto.self,
        CustomCategory.self,
    ]

    @Model
    final class MuscleEntry {
        @Attribute(.unique) var id: UUID
        var name: String
        var dateCreated: Date
        var category: String = "gym"
        var icon: String = "dumbbell"
        var sessions: [WorkoutSession] = []
        var exercises: [Exercise] = []
        var metricRaw: String = ""

        init(name: String, category: String, metricRaw: String) {
            self.id = UUID()
            self.name = name
            self.dateCreated = Date()
            self.category = category
            self.metricRaw = metricRaw
        }
    }

    @Model
    final class ProgressPhoto {
        @Attribute(.unique) var id: UUID
        var fileName: String
        var dateTaken: Date
        var note: String

        init(fileName: String, note: String) {
            self.id = UUID()
            self.fileName = fileName
            self.dateTaken = Date()
            self.note = note
        }
    }

    @Model
    final class CustomCategory {
        @Attribute(.unique) var id: String
        var name: String
        var icon: String
        var sortOrder: Int
        var tracksWeight: Bool
        var defaultMetricRaw: String = ""

        init(id: String, name: String, icon: String, sortOrder: Int) {
            self.id = id
            self.name = name
            self.icon = icon
            self.sortOrder = sortOrder
            self.tracksWeight = true
            self.defaultMetricRaw = MetricType.strength.rawValue
        }
    }
}

/// A store no inferred migration can open: `name` changes type.
enum IncompatibleSchema {
    @Model
    final class MuscleEntry {
        var name: Int = 0
        init() {}
    }
}

@MainActor
struct ICloudStoreMigrationTests {

    private func tempStore() -> URL {
        URL.temporaryDirectory.appending(path: "icloud-mig-\(UUID().uuidString).store")
    }

    private func cleanup(_ url: URL) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    private func isolatedDefaults() -> UserDefaults {
        let suite = "icloud-mig-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test
    func preICloudStoreOpensWithTheNewSchemaWithoutWiping() throws {
        let url = tempStore()
        defer { cleanup(url) }
        let day1 = Date.appCalendar.date(byAdding: .day, value: -3, to: Date())!
        let day2 = Date.appCalendar.date(byAdding: .day, value: -1, to: Date())!
        let entryId: UUID
        let categoryId = UUID().uuidString

        // 1. A 2.3.0 store on disk, with data in every entity and both Codable arrays.
        do {
            let oldSchema = Schema(PreICloudSchema.models)
            let container = try ModelContainer(
                for: oldSchema,
                configurations: ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
            )
            let ctx = ModelContext(container)
            let entry = PreICloudSchema.MuscleEntry(name: "Legs", category: categoryId,
                                                    metricRaw: MetricType.strength.rawValue)
            entry.sessions = [WorkoutSession(weight: 80, sets: 3, reps: 8, date: day1),
                              WorkoutSession(date: day2)]
            entry.exercises = [Exercise(name: "Squat",
                                        sessions: [WorkoutSession(weight: 100, date: day1)])]
            entryId = entry.id
            ctx.insert(entry)
            ctx.insert(PreICloudSchema.MuscleEntry(name: "Chest", category: "gym", metricRaw: ""))
            ctx.insert(PreICloudSchema.ProgressPhoto(fileName: "progress_a.jpg", note: "week 1"))
            ctx.insert(PreICloudSchema.CustomCategory(id: categoryId, name: "Climbing",
                                                      icon: "figure.climbing", sortOrder: 8))
            try ctx.save()
        }

        // 2. Open it the way the app does (local-only: a test host must never sync).
        let defaults = isolatedDefaults()
        let container = try AppSchema.openContainer(url: url, cloudKitDatabase: .none, defaults: defaults)
        let ctx = ModelContext(container)

        // 3. Nothing was wiped, and no fallback was needed.
        #expect(defaults.string(forKey: AppSchema.storeMovedAsideReasonKey) == nil)
        #expect(defaults.string(forKey: AppSchema.cloudKitFallbackReasonKey) == nil)

        // 4. Every field survived.
        let entries = try ctx.fetch(FetchDescriptor<MuscleEntry>())
        #expect(entries.count == 2)
        let legs = try #require(entries.first { $0.name == "Legs" })
        #expect(legs.id == entryId)
        #expect(legs.category == categoryId)
        #expect(legs.metric == .strength)
        #expect(legs.sessions.count == 2)
        #expect(legs.lastWeight == 80)
        #expect(legs.lastSets == 3)
        #expect(legs.exercises.map(\.name) == ["Squat"])
        #expect(legs.exercises.first?.lastWeight == 100)

        let photo = try #require(try ctx.fetch(FetchDescriptor<ProgressPhoto>()).first)
        #expect(photo.fileName == "progress_a.jpg")
        #expect(photo.note == "week 1")
        #expect(photo.imageData == nil)

        let category = try #require(try ctx.fetch(FetchDescriptor<CustomCategory>()).first)
        #expect(category.id == categoryId)
        #expect(category.defaultMetric == .strength)

        // 5. Pre-iCloud rows have no merge tiebreak until the one-time fill gives each
        //    its own.
        #expect(legs.mergeTiebreak.isEmpty)
        #expect(try AppSchema.fillMergeTiebreaks(in: ctx) == 4)
        let tiebreaks = entries.map(\.mergeTiebreak) + [photo.mergeTiebreak, category.mergeTiebreak]
        #expect(Set(tiebreaks).count == 4)
        #expect(!tiebreaks.contains(""))
        #expect(try AppSchema.fillMergeTiebreaks(in: ctx) == 0)

        // 6. The migrated store takes writes, including the new photo column.
        photo.imageData = Data([0xFF, 0xD8])
        ctx.insert(MuscleEntry(name: "Back"))
        try ctx.save()
        #expect(try ctx.fetch(FetchDescriptor<MuscleEntry>()).count == 3)
    }

    private func companions(of url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
            .filter { $0.hasPrefix(url.lastPathComponent) }
    }

    @Test
    func corruptStoreIsMovedAsideNotDeleted() throws {
        let url = tempStore()
        defer { cleanup(url); try? companions(of: url).forEach {
            try FileManager.default.removeItem(at: url.deletingLastPathComponent().appending(path: $0))
        } }
        try Data("not a sqlite file".utf8).write(to: url)

        let defaults = isolatedDefaults()
        let container = try AppSchema.openContainer(url: url, cloudKitDatabase: .none,
                                                    movesIncompatibleStoreAside: true, defaults: defaults)

        #expect(defaults.string(forKey: AppSchema.storeMovedAsideReasonKey)?.contains(".broken-") == true)
        #expect(try ModelContext(container).fetch(FetchDescriptor<MuscleEntry>()).isEmpty)
        let broken = try #require(try companions(of: url).first { $0.contains(".broken-") })
        let kept = try Data(contentsOf: url.deletingLastPathComponent().appending(path: broken))
        #expect(kept == Data("not a sqlite file".utf8))
    }

    @Test
    func incompatibleStoreIsMovedAsideOnlyWhenTheCallerAllowsIt() throws {
        let url = tempStore()
        defer { cleanup(url); try? companions(of: url).forEach {
            try FileManager.default.removeItem(at: url.deletingLastPathComponent().appending(path: $0))
        } }
        do {
            let schema = Schema([IncompatibleSchema.MuscleEntry.self])
            let container = try ModelContainer(
                for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let ctx = ModelContext(container)
            ctx.insert(IncompatibleSchema.MuscleEntry())
            try ctx.save()
        }

        // The App Intents path: throws, store untouched.
        let defaults = isolatedDefaults()
        var openError: (any Error)?
        do {
            _ = try AppSchema.openContainer(url: url, cloudKitDatabase: .none, defaults: defaults)
        } catch {
            openError = error
        }
        let error = try #require(openError)
        #expect(try companions(of: url).allSatisfy { !$0.contains(".broken-") })
        #expect(defaults.string(forKey: AppSchema.storeMovedAsideReasonKey) == nil)

        // Recovery depends on reading Core Data's code out of SwiftData's error. If an
        // SDK update breaks that, this fails instead of the app quietly never recovering.
        #expect(AppSchema.underlyingCocoaCode(of: error) == NSMigrationMissingMappingModelError)
        #expect(AppSchema.storeCanNeverOpen(at: url, openError: error))

        // The foreground app: moved aside, fresh store.
        let container = try AppSchema.openContainer(url: url, cloudKitDatabase: .none,
                                                    movesIncompatibleStoreAside: true, defaults: defaults)
        #expect(try ModelContext(container).fetch(FetchDescriptor<MuscleEntry>()).isEmpty)
        #expect(try companions(of: url).contains { $0.hasPrefix(url.lastPathComponent + ".broken-") })
    }

    /// An error that isn't about the model (here: the parent "directory" is a file)
    /// may be transient, so it is thrown and nothing is moved.
    @Test
    func otherOpenErrorsAreThrownNotRecovered() throws {
        let parent = URL.temporaryDirectory.appending(path: "not-a-dir-\(UUID().uuidString)")
        try Data("x".utf8).write(to: parent)
        defer { try? FileManager.default.removeItem(at: parent) }
        let defaults = isolatedDefaults()

        #expect(throws: (any Error).self) {
            try AppSchema.openContainer(url: parent.appending(path: "s.store"), cloudKitDatabase: .none,
                                        movesIncompatibleStoreAside: true, defaults: defaults)
        }
        #expect(defaults.string(forKey: AppSchema.storeMovedAsideReasonKey) == nil)
        #expect(try Data(contentsOf: parent) == Data("x".utf8))
    }

    /// CloudKit refuses to mirror a model with unique constraints, required values
    /// without a default, or required / one-way / `.deny` relationships. With
    /// `.automatic` the container would then fail to open on every device signed into
    /// iCloud. The factory falls back to local-only, but this catches it before release.
    @Test
    func schemaMeetsCloudKitMirroringRules() {
        for entity in AppSchema.schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a uniqueness constraint")
            for attribute in entity.attributes {
                #expect(!attribute.options.contains(.unique), "\(entity.name).\(attribute.name) is unique")
                #expect(attribute.isOptional || attribute.defaultValue != nil,
                        "\(entity.name).\(attribute.name) is required with no default")
            }
            for relationship in entity.relationships {
                #expect(relationship.isOptional, "\(entity.name).\(relationship.name) is required")
                #expect(relationship.inverseKeyPath != nil, "\(entity.name).\(relationship.name) has no inverse")
                #expect(relationship.deleteRule != .deny, "\(entity.name).\(relationship.name) uses .deny")
            }
        }
    }
}
