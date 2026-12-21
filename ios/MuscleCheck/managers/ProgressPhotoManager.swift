//
//  ProgressPhotoManager.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 23/04/2026.
//

import Foundation
import SwiftData
import UIKit

/// Custom errors for ProgressPhotoManager operations
enum ProgressPhotoError: LocalizedError {
    case saveFailed
    case invalidImage
    case photoNotFound

    var errorDescription: String? {
        switch self {
        case .saveFailed:
            return "Failed to save the photo to disk"
        case .invalidImage:
            return "The selected image could not be processed"
        case .photoNotFound:
            return "The specified photo was not found"
        }
    }
}

@MainActor
final class ProgressPhotoManager {
    private let context: ModelContextProtocol

    init(context: ModelContextProtocol) {
        self.context = context
    }

    /// Returns the directory where progress photos are stored on disk
    static func photosDirectory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ProgressPhotos")
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// Deletes a legacy photo file from disk. A no-op for photos without one: an
    /// empty name would resolve to the directory itself.
    func deleteImageFromDisk(_ fileName: String) {
        guard !fileName.isEmpty else { return }
        let fileURL = Self.photosDirectory().appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Adds a new progress photo. The JPEG goes into the record itself (external
    /// storage), so CloudKit backs it up along with the rest of the store.
    @discardableResult
    func addPhoto(image: UIImage, note: String = "") throws -> ProgressPhoto {
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            throw ProgressPhotoError.invalidImage
        }
        let photo = ProgressPhoto(imageData: data, note: note)
        context.insert(photo)
        try context.save()
        return photo
    }

    /// Copies photos that still live only as files in Documents/ProgressPhotos into
    /// their records, so CloudKit can back them up. Idempotent: photos that already
    /// have bytes, or whose file is gone, are skipped. The files themselves are left
    /// in place as a fallback; they are not read again once imported.
    /// - Returns: how many photos were imported.
    @discardableResult
    func importLegacyFiles(from directory: URL? = nil) throws -> Int {
        let directory = directory ?? Self.photosDirectory()
        var imported = 0
        for photo in try context.fetch(FetchDescriptor<ProgressPhoto>()) where photo.imageData == nil {
            guard !photo.fileName.isEmpty,
                  let data = try? Data(contentsOf: directory.appendingPathComponent(photo.fileName))
            else { continue }
            photo.imageData = data
            imported += 1
        }
        if imported > 0 { try context.save() }
        return imported
    }

    /// Fetches all progress photos sorted by date taken (newest first)
    func fetchAllPhotos() throws -> [ProgressPhoto] {
        let descriptor = FetchDescriptor<ProgressPhoto>(
            sortBy: [SortDescriptor(\.dateTaken, order: .reverse)]
        )
        return try context.fetch(descriptor)
    }

    /// Deletes a progress photo: removes the record and any legacy file on disk
    func deletePhoto(_ photo: ProgressPhoto) throws {
        deleteImageFromDisk(photo.fileName)
        context.delete(photo)
        try context.save()
    }
}
