//
//  ProgressPhoto.swift
//  MuscleCheck
//
//  Created by Alejandro De Jesus on 23/04/2026.
//

import Foundation
import SwiftData
import UIKit

@Model
class ProgressPhoto: Identifiable, Hashable, Equatable {
    // CloudKit mirroring rules: no unique constraints, every property optional or
    // defaulted. Duplicate ids that sync can produce are folded by `DuplicateMerger`.
    var id: UUID = UUID()
    /// Legacy: photos taken before iCloud backup were written to
    /// Documents/ProgressPhotos and only referenced here by name. CloudKit can't see
    /// those files, so `ProgressPhotoManager.importLegacyFiles()` copies their bytes
    /// into `imageData`. Empty for photos taken since.
    var fileName: String = ""
    var dateTaken: Date = Date()
    var note: String = ""
    /// Random per row, set when the row is created (or once at launch for rows that
    /// predate it). Two copies of one record share every other field, so this is
    /// what lets every device pick the same survivor in `DuplicateMerger`.
    var mergeTiebreak: String = ""
    /// The JPEG bytes. External storage keeps the SQLite file small; CloudKit mirrors
    /// the blob as an asset, which is what makes photos survive a reinstall.
    @Attribute(.externalStorage) var imageData: Data?

    init(fileName: String = "", imageData: Data? = nil, dateTaken: Date = Date(), note: String = "") {
        self.id = UUID()
        self.mergeTiebreak = UUID().uuidString
        self.fileName = fileName
        self.imageData = imageData
        self.dateTaken = dateTaken
        self.note = note
    }

    static func == (lhs: ProgressPhoto, rhs: ProgressPhoto) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    /// Full URL of the legacy file in Documents/ProgressPhotos. Nil for photos stored
    /// only in `imageData`.
    var fileURL: URL? {
        guard !fileName.isEmpty else { return nil }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return dir?.appendingPathComponent("ProgressPhotos").appendingPathComponent(fileName)
    }

    /// The stored bytes, falling back to the legacy file until it has been imported.
    func loadImage() -> UIImage? {
        if let imageData { return UIImage(data: imageData) }
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}
