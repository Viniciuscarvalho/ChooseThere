//
//  DataStore.swift
//  ChooseThere V2
//
//  The v2 SwiftData store, in its own folder beside (never over) the v1 store.
//

import Foundation
import SwiftData

/// Reads and writes available inside one `DataStoring` operation.
@MainActor
final class DataContext {
  private let model: ModelContext

  fileprivate init(_ model: ModelContext) {
    self.model = model
  }

  func places() throws -> [SavedPlace] {
    try model.fetch(FetchDescriptor<PlaceRecord>(sortBy: [SortDescriptor(\.id)])).map(\.value)
  }

  /// Inserts the place, or replaces the one with the same id.
  func upsert(_ place: SavedPlace) throws {
    let id = place.id
    var descriptor = FetchDescriptor<PlaceRecord>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    if let record = try model.fetch(descriptor).first {
      record.update(from: place)
    } else {
      model.insert(PlaceRecord(place))
    }
  }

  func place(id: String) throws -> SavedPlace? {
    try placeRecord(id: id)?.value
  }

  /// - Returns: whether there was such a place. Visits are never touched (BR18.1).
  func deletePlace(id: String) throws -> Bool {
    guard let record = try placeRecord(id: id) else { return false }
    model.delete(record)
    return true
  }

  private func placeRecord(id: String) throws -> PlaceRecord? {
    var descriptor = FetchDescriptor<PlaceRecord>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try model.fetch(descriptor).first
  }

  /// Only the visits of one place: the filter runs in the store, not over every visit.
  func visits(forRestaurant id: String, includingPhotos: Bool = false) throws -> [PlaceVisit] {
    try model.fetch(FetchDescriptor<VisitRecord>(predicate: #Predicate { $0.restaurantId == id }))
      .map { $0.value(includingPhoto: includingPhotos) }
  }

  func visits(includingPhotos: Bool = true) throws -> [PlaceVisit] {
    try model.fetch(FetchDescriptor<VisitRecord>())
      .map { $0.value(includingPhoto: includingPhotos) }
  }

  /// How many visits have this rating or more. Counted in the store: no row, and no
  /// photo, is read into memory.
  func countVisits(minRating: Int) throws -> Int {
    try model.fetchCount(
      FetchDescriptor<VisitRecord>(predicate: #Predicate { $0.rating >= minRating }))
  }

  func insert(_ visit: PlaceVisit) throws {
    model.insert(VisitRecord(visit))
  }

  /// With its photo.
  func visit(id: String) throws -> PlaceVisit? {
    try visitRecord(id: id)?.value(includingPhoto: true)
  }

  /// Writes the editable fields of the visit with the same id (BR7.1).
  /// - Returns: whether there was such a visit.
  func update(_ visit: PlaceVisit) throws -> Bool {
    guard let record = try visitRecord(id: visit.id) else { return false }
    record.update(from: visit)
    return true
  }

  private func visitRecord(id: String) throws -> VisitRecord? {
    var descriptor = FetchDescriptor<VisitRecord>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try model.fetch(descriptor).first
  }

  func pendingBora() throws -> PendingBora? {
    try model.fetch(FetchDescriptor<PendingBoraRecord>()).first?.value
  }

  /// Removes any pending "Bora" and stores `pending`, so there is never more than one.
  func replacePendingBora(with pending: PendingBora?) throws {
    for record in try model.fetch(FetchDescriptor<PendingBoraRecord>()) {
      model.delete(record)
    }
    if let pending {
      model.insert(PendingBoraRecord(pending))
    }
  }
}

/// Contract C1.
@MainActor
protocol DataStoring {
  /// Runs `work` and saves once. If `work` or the save fails, nothing is written.
  func transaction(_ work: (DataContext) throws -> Void) throws(DataStoreError)
  /// Runs a read-only `work`.
  func read<Value>(_ work: (DataContext) throws -> Value) throws(DataStoreError) -> Value
}

@MainActor
final class DataStore: DataStoring {
  static let folderName = "EscolheAiV2"
  static let fileName = "EscolheAi.store"

  nonisolated let container: ModelContainer
  private let save: (ModelContext) throws -> Void

  /// NFR1.4.
  private static var protection: [FileAttributeKey: Any] {
    [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
  }

  /// - Parameters:
  ///   - applicationSupport: parent of the v2 folder; tests pass a temporary one.
  ///   - save: how a context is committed; tests pass one that fails.
  ///   - protect: how the protection class is applied to the folder and each file in it.
  ///   - protectionFailed: told about each failure to apply it; the store stays open.
  init(
    applicationSupport: URL = .applicationSupportDirectory,
    save: @escaping (ModelContext) throws -> Void = { try $0.save() },
    protect: (URL) throws -> Void = { url in
      try FileManager.default.setAttributes(DataStore.protection, ofItemAtPath: url.path)
    },
    protectionFailed: (any Error) -> Void = { error in
      AppLog.failure(AppLog.data, "protect", .writeFailed, error)
    }
  ) throws(DataStoreError) {
    self.save = save
    let folder = applicationSupport.appendingPathComponent(Self.folderName, isDirectory: true)
    do {
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: true, attributes: Self.protection)
      let schema = Schema([PlaceRecord.self, VisitRecord.self, PendingBoraRecord.self])
      let configuration = ModelConfiguration(
        schema: schema, url: folder.appendingPathComponent(Self.fileName), cloudKitDatabase: .none)
      container = try ModelContainer(for: schema, configurations: [configuration])
    } catch {
      AppLog.failure(AppLog.data, "open", .openFailed, error)
      throw .openFailed
    }
    Self.applyProtection(to: folder, using: protect, failed: protectionFailed)
  }

  /// The folder may predate this launch, and SwiftData creates the files itself. A failure
  /// here is not a failure to open: the data is intact, and recovery would offer to erase
  /// it. A `-wal` or `-shm` file may also vanish between the listing and the change.
  private static func applyProtection(
    to folder: URL, using protect: (URL) throws -> Void, failed: (any Error) -> Void
  ) {
    var items = [folder]
    do {
      items += try FileManager.default.contentsOfDirectory(atPath: folder.path)
        .map { folder.appendingPathComponent($0) }
    } catch {
      failed(error)
    }
    for item in items {
      do {
        try protect(item)
      } catch {
        failed(error)
      }
    }
  }

  func transaction(_ work: (DataContext) throws -> Void) throws(DataStoreError) {
    // A context per operation: on failure it is dropped with everything still unsaved.
    let model = makeContext()
    do {
      try work(DataContext(model))
      try save(model)
    } catch {
      model.rollback()
      AppLog.failure(AppLog.data, "transaction", .writeFailed, error)
      throw .writeFailed
    }
  }

  func read<Value>(_ work: (DataContext) throws -> Value) throws(DataStoreError) -> Value {
    do {
      return try work(DataContext(makeContext()))
    } catch {
      AppLog.failure(AppLog.data, "read", .readFailed, error)
      throw .readFailed
    }
  }

  private func makeContext() -> ModelContext {
    let context = ModelContext(container)
    context.autosaveEnabled = false
    return context
  }
}
