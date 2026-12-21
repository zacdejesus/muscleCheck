//
//  ProgressPhotoManagerTests.swift
//  MuscleCheckTests
//
//  Guards the ProgressPhoto persistence path. `testProgressPhotoPersistsAlongsideMuscleEntry`
//  covers the regression where the App Intents actor created the shared store without
//  ProgressPhoto in its schema → "no such table: ZPROGRESSPHOTO".
//
//  Uses a throwaway on-disk store (unique temp URL) rather than isStoredInMemoryOnly:
//  the in-memory store traps on insert / doesn't reflect deletes reliably here, while
//  an on-disk store gives deterministic insert/delete/fetch semantics.
//

import Testing
@testable import MuscleCheck
import Foundation
import SwiftData
import UIKit

@MainActor
struct ProgressPhotoManagerTests {

    /// Fresh on-disk container at a unique temp URL, with an explicit (autosave-off)
    /// context so saves are deterministic. The store file is removed afterwards.
    private func makeContext() throws -> (ModelContext, URL) {
        let url = URL.temporaryDirectory.appending(path: "mc-tests-\(UUID().uuidString).store")
        let container = try ModelContainer(
            for: MuscleEntry.self, ProgressPhoto.self,
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
        return (ModelContext(container), url)
    }

    private func cleanup(_ url: URL) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    @Test
    func testProgressPhotoPersistsAlongsideMuscleEntry() throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }

        ctx.insert(ProgressPhoto(fileName: "leg.jpg", note: "leg day"))
        // Throws "no such table: ZPROGRESSPHOTO" if ProgressPhoto were missing from the schema.
        try ctx.save()

        let photos = try ProgressPhotoManager(context: ctx).fetchAllPhotos()
        #expect(photos.count == 1)
        #expect(photos.first?.note == "leg day")
        #expect(photos.first?.fileName == "leg.jpg")
    }

    @Test
    func testFetchAllPhotosSortedNewestFirst() throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }
        let cal = Date.appCalendar

        ctx.insert(ProgressPhoto(fileName: "old.jpg",
                                 dateTaken: cal.date(byAdding: .day, value: -5, to: Date())!))
        ctx.insert(ProgressPhoto(fileName: "new.jpg", dateTaken: Date()))
        try ctx.save()

        let photos = try ProgressPhotoManager(context: ctx).fetchAllPhotos()
        #expect(photos.map(\.fileName) == ["new.jpg", "old.jpg"])
    }

    @Test
    func testDeletePhotoRemovesRecord() throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }

        let photo = ProgressPhoto(fileName: "x.jpg")
        ctx.insert(photo)
        try ctx.save()

        let manager = ProgressPhotoManager(context: ctx)
        try manager.deletePhoto(photo)
        #expect(try manager.fetchAllPhotos().isEmpty)
    }

    @Test
    func addPhotoStoresTheBytesInTheRecordNotOnDisk() throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }

        let photo = try ProgressPhotoManager(context: ctx).addPhoto(image: image, note: "n")

        #expect(photo.imageData?.isEmpty == false)
        #expect(photo.fileName.isEmpty)
        #expect(photo.loadImage() != nil)
    }

    @Test
    func importLegacyFilesCopiesBytesOnceAndSkipsMissingFiles() async throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }
        let dir = URL.temporaryDirectory.appending(path: "legacy-photos-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data([0xFF, 0xD8, 0x01]).write(to: dir.appendingPathComponent("a.jpg"))

        let legacy = ProgressPhoto(fileName: "a.jpg")
        let missing = ProgressPhoto(fileName: "gone.jpg")
        let current = ProgressPhoto(imageData: Data([9]))
        [legacy, missing, current].forEach { ctx.insert($0) }
        try ctx.save()
        let container = ctx.container

        // Batch size 1 so more than one batch (and save) runs.
        #expect(try await ProgressPhotoManager.importLegacyFiles(into: container, from: dir, batchSize: 1) == 1)
        let fresh = ModelContext(container)
        let byId = Dictionary(uniqueKeysWithValues: try fresh.fetch(FetchDescriptor<ProgressPhoto>()).map { ($0.id, $0) })
        #expect(byId[legacy.id]?.imageData == Data([0xFF, 0xD8, 0x01]))
        #expect(byId[missing.id]?.imageData == nil)
        #expect(byId[current.id]?.imageData == Data([9]))
        // The file stays as a fallback, and a second run has nothing left to do.
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("a.jpg").path))
        #expect(try await ProgressPhotoManager.importLegacyFiles(into: container, from: dir) == 0)
    }

    @Test
    func deletingAPhotoWithoutAFileLeavesThePhotosDirectoryAlone() throws {
        let (ctx, url) = try makeContext()
        defer { cleanup(url) }
        let photo = ProgressPhoto(imageData: Data([1]))
        ctx.insert(photo)
        try ctx.save()
        let dir = ProgressPhotoManager.photosDirectory()

        try ProgressPhotoManager(context: ctx).deletePhoto(photo)

        #expect(FileManager.default.fileExists(atPath: dir.path))
    }
}
