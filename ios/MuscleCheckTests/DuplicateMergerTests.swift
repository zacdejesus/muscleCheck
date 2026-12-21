//
//  DuplicateMergerTests.swift
//  MuscleCheckTests
//
//  The duplicates iCloud sync produces, reproduced in a real store (MockContext can't
//  fetch or delete): a reinstall that seeded defaults next to the imported history,
//  copies with the same id, custom categories created on two devices, and photos.
//  On-disk temp stores, not in-memory: photos use external storage, which needs a
//  real file location.
//

import Testing
import SwiftData
import Foundation
@testable import MuscleCheck

@MainActor
final class DuplicateMergerTests {

    private let cal = Date.appCalendar
    private var containers: [(ModelContainer, URL)] = []

    deinit {
        for (_, url) in containers {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
            }
        }
    }

    /// A fresh store per call; the container is kept alive until the test ends.
    private func makeContext() throws -> ModelContext {
        let url = URL.temporaryDirectory.appending(path: "dedupe-\(UUID().uuidString).store")
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
        containers.append((container, url))
        return container.mainContext
    }

    private func daysAgo(_ n: Int) -> Date {
        cal.date(byAdding: .day, value: -n, to: Date())!
    }

    private func entry(_ name: String, created: Date, sessionsDaysAgo: [Int] = []) -> MuscleEntry {
        let entry = MuscleEntry(name: name)
        entry.dateCreated = created
        for day in sessionsDaysAgo { entry.markTrained(on: daysAgo(day)) }
        return entry
    }

    @Test
    func reinstallSeedMergesIntoImportedHistoryAndKeepsTheOldest() throws {
        let ctx = try makeContext()
        // From iCloud: months of history.
        let imported = entry("Chest", created: daysAgo(200), sessionsDaysAgo: [30, 9, 2])
        imported.addExercise(name: "Bench press", metric: .strength, icon: "dumbbell")
        // Seeded by onboarding on the new phone, and already checked once there.
        let seeded = entry("chest ", created: Date(), sessionsDaysAgo: [0])
        let back = entry("Back", created: Date())
        [imported, seeded, back].forEach { ctx.insert($0) }
        try ctx.save()

        let result = try DuplicateMerger.mergeDuplicates(in: ctx)

        #expect(result.entries == 1)
        let entries = try ctx.fetch(FetchDescriptor<MuscleEntry>())
        #expect(Set(entries.map(\.name)) == ["Chest", "Back"])
        let chest = try #require(entries.first { $0.name == "Chest" })
        #expect(chest.id == imported.id)
        #expect(chest.sessions.count == 4)
        #expect(chest.exercises.map(\.name) == ["Bench press"])
    }

    @Test
    func sameDaySessionsCombineWithoutLosingValues() throws {
        let ctx = try makeContext()
        let older = entry("Legs", created: daysAgo(10))
        older.setSession(on: daysAgo(1), input: SessionInput(weightKg: 100))
        let newer = entry("Legs", created: daysAgo(5))
        newer.setSession(on: daysAgo(1), input: SessionInput(weightKg: 90, sets: 3, reps: 8))
        newer.setSession(on: daysAgo(3), input: SessionInput(weightKg: 95))
        [older, newer].forEach { ctx.insert($0) }
        try ctx.save()

        try DuplicateMerger.mergeDuplicates(in: ctx)

        let legs = try #require(try ctx.fetch(FetchDescriptor<MuscleEntry>()).first)
        #expect(legs.sessions.count == 2)
        let yesterday = try #require(legs.sessions.first { cal.isDate($0.date, inSameDayAs: daysAgo(1)) })
        #expect(yesterday.weight == 100)   // survivor's value wins
        #expect(yesterday.sets == 3)       // gaps filled from the copy
        #expect(yesterday.reps == 8)
    }

    @Test
    func exercisesWithTheSameNameMergeTheirSessions() throws {
        let ctx = try makeContext()
        let older = entry("Legs", created: daysAgo(10))
        let squatA = older.addExercise(name: "Squat", metric: .strength, icon: "x")
        older.logExercise(id: squatA.id, input: SessionInput(weightKg: 100), date: daysAgo(4))
        let newer = entry("Legs", created: daysAgo(2))
        let squatB = newer.addExercise(name: "squat", metric: .strength, icon: "x")
        newer.logExercise(id: squatB.id, input: SessionInput(weightKg: 105), date: daysAgo(1))
        let lunge = newer.addExercise(name: "Lunge", metric: .strength, icon: "x")
        newer.logExercise(id: lunge.id, input: SessionInput(weightKg: 20), date: daysAgo(1))
        [older, newer].forEach { ctx.insert($0) }
        try ctx.save()

        try DuplicateMerger.mergeDuplicates(in: ctx)

        let legs = try #require(try ctx.fetch(FetchDescriptor<MuscleEntry>()).first)
        #expect(legs.exercises.map(\.name) == ["Squat", "Lunge"])
        #expect(legs.exercises.first?.sessions.count == 2)
        #expect(legs.exercises.first?.id == squatA.id)
        #expect(legs.sessions.count == 2)  // the group's own days: 4 and 1 days ago
    }

    @Test
    func sameIdCopiesMergeEvenAfterARename() throws {
        let ctx = try makeContext()
        let original = entry("Abs", created: daysAgo(30), sessionsDaysAgo: [5])
        let copy = entry("Core", created: daysAgo(30), sessionsDaysAgo: [1])
        copy.id = original.id
        [original, copy].forEach { ctx.insert($0) }
        try ctx.save()

        let result = try DuplicateMerger.mergeDuplicates(in: ctx)

        #expect(result.entries == 1)
        let left = try ctx.fetch(FetchDescriptor<MuscleEntry>())
        #expect(left.count == 1)
        #expect(left.first?.sessions.count == 2)
    }

    @Test
    func mergingIsIdempotentAndPicksTheSameSurvivorRegardlessOfOrder() throws {
        let created = daysAgo(3)
        var survivors: [UUID] = []
        for reversed in [false, true] {
            let ctx = try makeContext()
            // Same creation date: the id breaks the tie, on every device.
            let a = entry("Back", created: created)
            let b = entry("Back", created: created)
            a.id = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
            b.id = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
            (reversed ? [b, a] : [a, b]).forEach { ctx.insert($0) }
            try ctx.save()

            #expect(try DuplicateMerger.mergeDuplicates(in: ctx).total == 1)
            #expect(try DuplicateMerger.mergeDuplicates(in: ctx).total == 0)
            survivors += try ctx.fetch(FetchDescriptor<MuscleEntry>()).map(\.id)
        }
        #expect(survivors == [survivors[0], survivors[0]])
        #expect(survivors.first?.uuidString.hasSuffix("0A") == true)
    }

    @Test
    func customCategoriesMergeByIdAndByNameAndEntriesFollowTheSurvivor() throws {
        let ctx = try makeContext()
        let first = CustomCategory(id: "cat-a", name: "Climbing", icon: "figure.climbing", sortOrder: 8)
        let sameId = CustomCategory(id: "cat-a", name: "Climbing", icon: "figure.climbing", sortOrder: 8)
        let sameName = CustomCategory(id: "cat-b", name: "climbing", icon: "mountain.2", sortOrder: 9)
        let other = CustomCategory(id: "cat-c", name: "Dance", icon: "figure.dance", sortOrder: 10)
        let onB = MuscleEntry(name: "Bouldering", category: "cat-b")
        [first, sameId, sameName, other].forEach { ctx.insert($0) }
        ctx.insert(onB)
        try ctx.save()

        let result = try DuplicateMerger.mergeDuplicates(in: ctx)

        #expect(result.categories == 2)
        let categories = try ctx.fetch(FetchDescriptor<CustomCategory>())
        #expect(Set(categories.map(\.id)) == ["cat-a", "cat-c"])
        #expect(onB.category == "cat-a")
    }

    /// Two devices restored from the same backup both upgrade: each has its own copy of
    /// the same record (same id, same dateCreated), and after sync both see both. They
    /// must delete the SAME copy, whatever order their stores return rows in, or each
    /// deletes a different one and both are gone after sync.
    @Test
    func copiesOfOneRecordKeepTheSameSurvivorOnEveryDevice() throws {
        let created = daysAgo(100)
        let id = UUID()
        var survivors: [String] = []
        for deviceOrder in [false, true] {
            let ctx = try makeContext()
            let onA = entry("Chest", created: created, sessionsDaysAgo: [3])
            let onB = entry("Chest", created: created, sessionsDaysAgo: [1])
            onA.id = id
            onB.id = id
            onA.mergeTiebreak = "tiebreak-A"
            onB.mergeTiebreak = "tiebreak-B"
            (deviceOrder ? [onB, onA] : [onA, onB]).forEach { ctx.insert($0) }
            try ctx.save()

            try DuplicateMerger.mergeDuplicates(in: ctx)

            let left = try ctx.fetch(FetchDescriptor<MuscleEntry>())
            #expect(left.count == 1)
            #expect(left.first?.sessions.count == 2)
            survivors += left.map(\.mergeTiebreak)
        }
        #expect(survivors == ["tiebreak-A", "tiebreak-A"])
    }

    /// Without a tiebreak (a row from before the field, not filled yet) two copies of
    /// one record can't be ordered the same everywhere, so neither is deleted.
    @Test
    func copiesWithoutATiebreakAreLeftAlone() throws {
        let ctx = try makeContext()
        let created = daysAgo(100)
        let a = entry("Chest", created: created)
        let b = entry("Chest", created: created)
        b.id = a.id
        a.mergeTiebreak = ""
        b.mergeTiebreak = ""
        [a, b].forEach { ctx.insert($0) }
        let category = CustomCategory(id: "cat", name: "Climbing", icon: "x", sortOrder: 8)
        let categoryCopy = CustomCategory(id: "cat", name: "Climbing", icon: "x", sortOrder: 8)
        categoryCopy.mergeTiebreak = category.mergeTiebreak
        [category, categoryCopy].forEach { ctx.insert($0) }
        try ctx.save()

        #expect(try DuplicateMerger.mergeDuplicates(in: ctx).total == 0)
        #expect(try ctx.fetch(FetchDescriptor<MuscleEntry>()).count == 2)
        #expect(try ctx.fetch(FetchDescriptor<CustomCategory>()).count == 2)
    }

    @Test
    func photoCopiesCollapseAndTheSurvivorKeepsTheBytes() throws {
        let ctx = try makeContext()
        let survivor = ProgressPhoto(fileName: "legacy.jpg")
        let copy = ProgressPhoto(fileName: "legacy.jpg", imageData: Data([1, 2, 3]))
        copy.id = survivor.id
        survivor.mergeTiebreak = "a"
        copy.mergeTiebreak = "b"
        let unrelated = ProgressPhoto(imageData: Data([4]))
        [survivor, copy, unrelated].forEach { ctx.insert($0) }
        try ctx.save()

        let result = try DuplicateMerger.mergeDuplicates(in: ctx)

        #expect(result.photos == 1)
        let photos = try ctx.fetch(FetchDescriptor<ProgressPhoto>())
        #expect(photos.count == 2)
        #expect(photos.first { $0.id == survivor.id }?.imageData == Data([1, 2, 3]))
    }

    @Test
    func noDuplicatesMeansNoSave() throws {
        let ctx = try makeContext()
        ctx.insert(entry("Chest", created: daysAgo(1)))
        ctx.insert(entry("Back", created: daysAgo(1)))
        try ctx.save()

        #expect(try DuplicateMerger.mergeDuplicates(in: ctx) == DuplicateMerger.Result())
        #expect(!ctx.hasChanges)
    }
}
