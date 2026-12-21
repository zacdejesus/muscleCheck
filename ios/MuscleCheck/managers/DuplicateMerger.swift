//
//  DuplicateMerger.swift
//  MuscleCheck
//
//  CloudKit can't mirror `@Attribute(.unique)`, so the store can end up holding the
//  same logical record twice once iCloud sync is on:
//  - a reinstall or a new iPhone runs onboarding and seeds "Chest", "Back"… while
//    the user's older "Chest" is still on its way down from iCloud;
//  - the `insertDefaultMuscleEntries` safety net seeds the same names;
//  - two devices create the same group (or custom category) before they sync.
//
//  This folds those duplicates back into one record. Rules:
//  - Groups are the same if they share an `id` or a normalized name (the app already
//    treats names as unique, case-insensitively, across all categories: see
//    `MuscleEntryManager.addEntry`).
//  - Custom categories are the same if they share an `id` or a normalized name; entries
//    pointing at a dropped category id are moved to the survivor's id.
//  - Photos are the same only if they share an `id`.
//
//  It is deterministic, so two devices running it on the same data delete the same
//  records and keep the same survivor (the oldest), and their results converge
//  through sync instead of ping-ponging. It is idempotent, and it never drops a session:
//  the loser's sessions and exercises are merged into the survivor before it is deleted.
//

import Foundation
import SwiftData

@MainActor
enum DuplicateMerger {

    struct Result: Equatable {
        var entries = 0
        var categories = 0
        var photos = 0
        var total: Int { entries + categories + photos }
    }

    /// Merges every duplicate in the store and saves once if anything changed.
    @discardableResult
    static func mergeDuplicates(in context: ModelContextProtocol) throws -> Result {
        var result = Result()
        result.categories = try mergeCategories(in: context)
        result.entries = try mergeEntries(in: context)
        result.photos = try mergePhotos(in: context)
        if result.total > 0 { try context.save() }
        return result
    }

    // MARK: - Groups

    private static func mergeEntries(in context: ModelContextProtocol) throws -> Int {
        // Oldest first, ties broken by id: the same survivor on every device.
        let entries = try context.fetch(FetchDescriptor<MuscleEntry>()).sorted {
            ($0.dateCreated, $0.id.uuidString) < ($1.dateCreated, $1.id.uuidString)
        }
        var survivorById: [UUID: MuscleEntry] = [:]
        var survivorByName: [String: MuscleEntry] = [:]
        var merged = 0

        for entry in entries {
            let name = MuscleEntryManager.normalizedName(entry.name)
            guard let survivor = survivorById[entry.id] ?? survivorByName[name] else {
                survivorById[entry.id] = entry
                survivorByName[name] = entry
                continue
            }
            absorb(entry, into: survivor)
            // The loser's keys keep pointing at the survivor, so a third copy that
            // matches only the loser (by id or name) still lands in the same place.
            survivorById[entry.id] = survivor
            survivorByName[name] = survivor
            context.delete(entry)
            merged += 1
        }
        return merged
    }

    private static func absorb(_ loser: MuscleEntry, into survivor: MuscleEntry) {
        survivor.sessions = mergeSessions(survivor.sessions, loser.sessions)

        var exercises = survivor.exercises
        for exercise in loser.exercises {
            if let idx = exercises.firstIndex(where: { $0.id == exercise.id || sameName($0.name, exercise.name) }) {
                exercises[idx].sessions = mergeSessions(exercises[idx].sessions, exercise.sessions)
            } else {
                exercises.append(exercise)
            }
        }
        survivor.exercises = exercises

        if survivor.metricRaw.isEmpty { survivor.metricRaw = loser.metricRaw }
    }

    /// One session per calendar day, as everywhere else in the app. On a day both
    /// sides logged, the survivor's values win and the loser only fills the gaps.
    static func mergeSessions(_ kept: [WorkoutSession], _ incoming: [WorkoutSession]) -> [WorkoutSession] {
        let cal = Date.appCalendar
        var result = kept
        for session in incoming {
            guard let idx = result.firstIndex(where: { cal.isDate($0.date, inSameDayAs: session.date) }) else {
                result.append(session)
                continue
            }
            result[idx].weight = result[idx].weight ?? session.weight
            result[idx].sets = result[idx].sets ?? session.sets
            result[idx].reps = result[idx].reps ?? session.reps
            result[idx].durationSeconds = result[idx].durationSeconds ?? session.durationSeconds
            result[idx].distanceMeters = result[idx].distanceMeters ?? session.distanceMeters
        }
        return result
    }

    /// Same rule as `MuscleEntry.addExercise`: case- and accent-insensitive.
    private static func sameName(_ lhs: String, _ rhs: String) -> Bool {
        lhs.trimmingCharacters(in: .whitespacesAndNewlines)
            .compare(rhs.trimmingCharacters(in: .whitespacesAndNewlines),
                     options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    // MARK: - Custom categories

    private static func mergeCategories(in context: ModelContextProtocol) throws -> Int {
        let categories = try context.fetch(FetchDescriptor<CustomCategory>()).sorted {
            ($0.sortOrder, $0.id, $0.name) < ($1.sortOrder, $1.id, $1.name)
        }
        var survivorById: [String: CustomCategory] = [:]
        var survivorByName: [String: CustomCategory] = [:]
        var movedIds: [String: String] = [:]
        var merged = 0

        for category in categories {
            let name = MuscleEntryManager.normalizedName(category.name)
            guard let survivor = survivorById[category.id] ?? survivorByName[name] else {
                survivorById[category.id] = category
                survivorByName[name] = category
                continue
            }
            if category.id != survivor.id { movedIds[category.id] = survivor.id }
            survivorById[category.id] = survivor
            survivorByName[name] = survivor
            context.delete(category)
            merged += 1
        }

        if !movedIds.isEmpty {
            for entry in try context.fetch(FetchDescriptor<MuscleEntry>()) {
                if let target = movedIds[entry.category] { entry.category = target }
            }
        }
        return merged
    }

    // MARK: - Photos

    private static func mergePhotos(in context: ModelContextProtocol) throws -> Int {
        // Prefer the copy that already carries its bytes.
        let photos = try context.fetch(FetchDescriptor<ProgressPhoto>()).sorted {
            ($0.imageData == nil ? 1 : 0, $0.fileName) < ($1.imageData == nil ? 1 : 0, $1.fileName)
        }
        var seen = Set<UUID>()
        var merged = 0
        for photo in photos where !seen.insert(photo.id).inserted {
            // Only the record goes: a legacy file can be shared by both copies.
            context.delete(photo)
            merged += 1
        }
        return merged
    }
}
