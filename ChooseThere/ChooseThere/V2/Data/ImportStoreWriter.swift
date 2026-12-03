//
//  ImportStoreWriter.swift
//  ChooseThere V2
//
//  Writes an import away from the main actor, in one transaction (BR24.7, NFR2.20, NFR9.36).
//

import Foundation
import SwiftData

/// Reads and writes inside one import transaction. Made and used only inside
/// `ImportStoreWriter.run`, so it never leaves the actor that owns its context.
nonisolated final class ImportContext {
  private let model: ModelContext
  private var placeIndex: [String: PlaceRecord]?
  private var visitIndex: [String: VisitRecord]?

  init(_ model: ModelContext) {
    self.model = model
  }

  // MARK: Reading

  func places() throws -> [SavedPlace] {
    try model.fetch(FetchDescriptor<PlaceRecord>(sortBy: [SortDescriptor(\.id)])).map(\.value)
  }

  /// Without the photos: they are not read at all.
  func visits() throws -> [PlaceVisit] {
    try model.fetch(FetchDescriptor<VisitRecord>()).map { $0.value(includingPhoto: false) }
  }

  func pendingBora() throws -> PendingBora? {
    try model.fetch(FetchDescriptor<PendingBoraRecord>()).first?.value
  }

  // MARK: Writing

  /// Places, visits and the pending "Bora".
  func removeAll() throws {
    for record in try model.fetch(FetchDescriptor<PlaceRecord>()) { model.delete(record) }
    for record in try model.fetch(FetchDescriptor<VisitRecord>()) { model.delete(record) }
    for record in try model.fetch(FetchDescriptor<PendingBoraRecord>()) { model.delete(record) }
    placeIndex = [:]
    visitIndex = [:]
  }

  /// The same id is replaced, never duplicated.
  func upsert(place: SavedPlace) throws {
    if let record = try places_()[place.id] {
      record.update(from: place)
    } else {
      let record = PlaceRecord(place)
      model.insert(record)
      // In place: a local copy of the index would be copied whole on every insert.
      placeIndex?[place.id] = record
    }
  }

  /// Keeps the identity, `recordedAt` and, when the file has none, the stored photo.
  func upsert(visit: PlaceVisit) throws {
    if let record = try visits_()[visit.id] {
      let stored = record.photo
      record.update(from: visit)
      if visit.photo == nil { record.photo = stored }
      record.date = visit.date
      record.recordedAt = visit.recordedAt
    } else {
      let record = VisitRecord(visit)
      model.insert(record)
      visitIndex?[visit.id] = record
    }
  }

  func replacePendingBora(with pending: PendingBora?) throws {
    for record in try model.fetch(FetchDescriptor<PendingBoraRecord>()) { model.delete(record) }
    if let pending { model.insert(PendingBoraRecord(pending)) }
  }

  // MARK: Indexes

  /// One read, then every upsert is a lookup (NFR2.20).
  private func places_() throws -> [String: PlaceRecord] {
    if let placeIndex { return placeIndex }
    let all = try model.fetch(FetchDescriptor<PlaceRecord>())
    let index = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    placeIndex = index
    return index
  }

  private func visits_() throws -> [String: VisitRecord] {
    if let visitIndex { return visitIndex }
    let all = try model.fetch(FetchDescriptor<VisitRecord>())
    let index = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    visitIndex = index
    return index
  }
}

/// Runs the writes of an import on its own context, so the main actor stays free.
actor ImportStoreWriter {
  private let container: ModelContainer
  private let save: @Sendable (ModelContext) throws -> Void

  init(
    container: ModelContainer,
    save: @escaping @Sendable (ModelContext) throws -> Void = { try $0.save() }
  ) {
    self.container = container
    self.save = save
  }

  /// Runs `work` and saves once. If `work` or the save fails, nothing is written.
  func run<Result: Sendable>(_ work: @Sendable (ImportContext) throws -> Result)
    throws(DataStoreError) -> Result
  {
    let model = ModelContext(container)
    model.autosaveEnabled = false
    do {
      let result = try work(ImportContext(model))
      try save(model)
      return result
    } catch {
      model.rollback()
      AppLog.failure(AppLog.data, "import.transaction", .writeFailed, error)
      throw .writeFailed
    }
  }
}
