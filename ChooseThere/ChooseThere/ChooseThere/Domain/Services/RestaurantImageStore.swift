//
//  RestaurantImageStore.swift
//  ChooseThere
//
//  Disk cache for locally-resolved restaurant photos (e.g. Apple Look Around snapshots).
//

import Foundation
import OSLog

/// Reads and writes restaurant photo files under `Application Support/RestaurantImages/`.
///
/// Only the filename (not a full path) is ever persisted on `RestaurantModel`/`Restaurant`
/// — this store is the single place that knows the actual directory, so it can move
/// without touching SwiftData. Image bytes are never stored in SwiftData itself: a
/// 115+ row table with embedded blobs would bloat every `fetchAll()`.
actor RestaurantImageStore {
  static let shared = RestaurantImageStore()

  private let logger = Logger(subsystem: "ChooseThere", category: "RestaurantImageStore")
  private let fileManager = FileManager.default

  private lazy var directoryURL: URL? = {
    guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    let url = appSupport.appendingPathComponent("RestaurantImages", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    } catch {
      logger.error("Failed to create RestaurantImages directory: \(error.localizedDescription)")
      return nil
    }
    return url
  }()

  private init() {}

  /// Writes `data` to disk under a filename derived from `restaurantId`, returning the
  /// filename to persist (via `RestaurantRepository.updateImage`). Overwrites any
  /// existing file for the same restaurant.
  func save(_ data: Data, forRestaurantId restaurantId: String) -> String? {
    guard let directoryURL else { return nil }
    let filename = Self.filename(forRestaurantId: restaurantId)
    let fileURL = directoryURL.appendingPathComponent(filename)
    do {
      try data.write(to: fileURL, options: .atomic)
      return filename
    } catch {
      logger.error("Failed to write image for \(restaurantId, privacy: .public): \(error.localizedDescription)")
      return nil
    }
  }

  /// Reads the image bytes for a previously-saved filename, or `nil` if missing/unreadable.
  func read(filename: String) -> Data? {
    guard let directoryURL else { return nil }
    let fileURL = directoryURL.appendingPathComponent(filename)
    return try? Data(contentsOf: fileURL)
  }

  /// Deletes the file for a filename, if any. Safe to call even if it doesn't exist.
  func delete(filename: String) {
    guard let directoryURL else { return }
    let fileURL = directoryURL.appendingPathComponent(filename)
    try? fileManager.removeItem(at: fileURL)
  }

  /// Stable filename for a restaurant's cached photo. The extension is cosmetic —
  /// `UIImage(data:)` sniffs the real format from the bytes regardless — but callers
  /// (`LookAroundSnapshotService`) write JPEG data, so `.jpg` matches what's on disk.
  private static func filename(forRestaurantId restaurantId: String) -> String {
    let safeId = restaurantId.replacingOccurrences(of: "/", with: "_")
    return "\(safeId).jpg"
  }
}
