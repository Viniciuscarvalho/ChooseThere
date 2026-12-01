//
//  RecordModel.swift
//  ChooseThere V2
//
//  The draft of one visit record. Only the rating is required (BR5.1 to BR5.3).
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class RecordModel {
  /// 0 while no star was chosen.
  var rating = 0
  var date: Date
  var wouldReturn: WouldReturn?
  var matched: Bool?
  var tags: Set<VisitTag> = []
  var comment = ""
  private(set) var photo: Data?
  /// While a picked photo is being read and reduced, saving waits for it.
  private(set) var isLoadingPhoto = false
  private(set) var error: String?

  /// Reads the picked photo; `nil` when it has no data.
  typealias PhotoSource = @MainActor () async throws -> Data?
  typealias PhotoReduction = @Sendable (Data) async -> Data?

  let place: PlaceSnapshot
  @ObservationIgnored private let openedAt: Date
  @ObservationIgnored private let visits: any VisitRecording
  @ObservationIgnored private let reduce: PhotoReduction
  @ObservationIgnored private var photoTask: Task<Void, Never>?
  /// Identifies the load whose result still counts.
  @ObservationIgnored private var photoRequest = 0

  init(
    pending: PendingBora,
    visits: any VisitRecording,
    reduce: @escaping PhotoReduction = { await PhotoReducer.reduce($0) }
  ) {
    place = PlaceSnapshot(
      restaurantId: pending.restaurantId, name: pending.restaurantName, latitude: pending.latitude,
      longitude: pending.longitude, address: pending.address, cuisine: pending.cuisine)
    self.visits = visits
    self.reduce = reduce
    openedAt = Date()
    date = openedAt
  }

  var canSave: Bool { (1...5).contains(rating) && !isLoadingPhoto }

  /// What the save bar says: the last failure, or why saving is not possible yet.
  var saveMessage: String? {
    if let error { return error }
    if isLoadingPhoto { return "Carregando a foto…" }
    return canSave ? nil : "Escolha uma nota para salvar."
  }

  /// Whether closing would lose something.
  var hasData: Bool {
    rating > 0 || wouldReturn != nil || matched != nil || !tags.isEmpty || !comment.isEmpty
      || photo != nil || isLoadingPhoto || date != openedAt
  }

  /// Replaces any load in progress; only the latest one can attach its photo.
  /// - Returns: the load, so tests can wait for it.
  @discardableResult
  func loadPhoto(from source: @escaping PhotoSource) -> Task<Void, Never> {
    cancelPhotoLoad()
    let request = photoRequest
    isLoadingPhoto = true
    error = nil
    let task = Task { [reduce] in
      var reduced: Data?
      do {
        if let data = try await source() {
          reduced = await reduce(data)
        }
      } catch {
        let error = error as NSError
        AppLog.visits.debug(
          "photo load failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
      }
      // Cancelled or replaced: neither its photo nor its failure matters anymore.
      guard request == photoRequest else { return }
      isLoadingPhoto = false
      if let reduced {
        photo = reduced
      } else {
        self.error = "Não deu para usar essa foto."
      }
    }
    photoTask = task
    return task
  }

  func removePhoto() {
    cancelPhotoLoad()
    photo = nil
  }

  private func cancelPhotoLoad() {
    photoTask?.cancel()
    photoTask = nil
    photoRequest += 1
    isLoadingPhoto = false
  }

  /// Returns whether the visit was saved; on failure everything typed stays.
  func save() -> Bool {
    guard canSave else { return false }
    let trimmed = comment.trimmingCharacters(in: .whitespacesAndNewlines)
    let draft = VisitDraft(
      place: place, date: date, rating: rating, wouldReturn: wouldReturn, matched: matched,
      tags: tags, comment: trimmed.isEmpty ? nil : trimmed, photo: photo)
    do throws(DataStoreError) {
      _ = try visits.register(draft)
      error = nil
      return true
    } catch {
      self.error =
        "Não deu para salvar. O que você preencheu continua aqui. Toque em Salvar para tentar de novo."
      return false
    }
  }
}
