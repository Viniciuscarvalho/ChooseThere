//
//  VisitService.swift
//  ChooseThere V2
//
//  Contract C3 over the v2 store.
//

import Foundation
import OSLog

@MainActor
final class VisitService: VisitRecording {
  private let store: any DataStoring
  private let now: () -> Date
  private let calendar: Calendar
  /// Follows the pending "Bora": scheduled with it, cancelled when it ends (BR9.3). Only
  /// after the write succeeds.
  private let reminder: (any ReminderScheduling)?

  init(
    store: any DataStoring,
    now: @escaping () -> Date = { Date() },
    calendar: Calendar = .current,
    reminder: (any ReminderScheduling)? = nil
  ) {
    self.store = store
    self.now = now
    self.calendar = calendar
    self.reminder = reminder
  }

  func register(_ draft: VisitDraft) throws(DataStoreError) -> PlaceVisit {
    let now = now()
    guard VisitRules.isValid(draft, now: now, calendar: calendar),
      let restaurantId = draft.place.restaurantId
    else {
      AppLog.visits.error("register writeFailed: invalid draft")
      throw .writeFailed
    }

    var visit = PlaceVisit(
      id: UUID().uuidString, restaurantId: restaurantId, restaurantName: draft.place.name,
      latitude: draft.place.latitude, longitude: draft.place.longitude,
      cuisine: draft.place.cuisine, date: draft.date, recordedAt: now, rating: draft.rating,
      wouldReturn: draft.wouldReturn, matched: draft.matched, tags: draft.tags,
      comment: draft.comment, photo: draft.photo)

    // The visit and the end of the pending "Bora" are one write (BR5.3).
    var endedPending = false
    try store.transaction { context in
      if var saved = try context.places().first(where: { $0.id == restaurantId }) {
        visit.tagsOfPlace = saved.tags
        visit.latitude = saved.latitude
        visit.longitude = saved.longitude
        // Visited, so the place leaves "Quero ir" and stays on the list (BR19.3).
        if saved.wantToGo {
          saved.wantToGo = false
          try context.upsert(saved)
        }
      }
      try context.insert(visit)
      if let pending = try context.pendingBora(), VisitRules.isSame(pending, as: draft.place) {
        try context.replacePendingBora(with: nil)
        endedPending = true
      }
    }
    if endedPending { reminder?.cancel() }
    return visit
  }

  func pendingBora() throws(DataStoreError) -> PendingBora? {
    guard let pending = try store.read({ try $0.pendingBora() }) else { return nil }
    guard VisitRules.isExpired(pending, now: now()) else { return pending }
    try discardPendingBora()
    return nil
  }

  func setPendingBora(_ place: PlaceSnapshot) throws(DataStoreError) {
    let pending = PendingBora(
      id: UUID().uuidString, restaurantId: place.restaurantId, restaurantName: place.name,
      latitude: place.latitude, longitude: place.longitude, address: place.address,
      cuisine: place.cuisine, createdAt: now())
    try store.transaction { try $0.replacePendingBora(with: pending) }
    reminder?.schedule(for: pending)
  }

  func discardPendingBora() throws(DataStoreError) {
    try store.transaction { try $0.replacePendingBora(with: nil) }
    reminder?.cancel()
  }

  func visits() throws(DataStoreError) -> [PlaceVisit] {
    let all = try store.read { try $0.visits(includingPhotos: false) }
    return VisitRules.latestFirst(all, calendar: calendar)
  }

  func ratedHighCount(atLeast rating: Int) throws(DataStoreError) -> Int {
    try store.read { try $0.countVisits(minRating: rating) }
  }

  func visits(forRestaurant id: String) throws(DataStoreError) -> [PlaceVisit] {
    let ofPlace = try store.read { try $0.visits(forRestaurant: id) }
    return VisitRules.latestFirst(ofPlace, calendar: calendar)
  }

  func visit(id: String) throws(DataStoreError) -> PlaceVisit? {
    try store.read { try $0.visit(id: id) }
  }

  func update(_ visit: PlaceVisit) throws(DataStoreError) {
    guard
      VisitRules.isValid(rating: visit.rating, date: visit.date, now: now(), calendar: calendar)
    else {
      AppLog.visits.error("update writeFailed: invalid visit")
      throw .writeFailed
    }
    var found = false
    try store.transaction { found = try $0.update(visit) }
    guard found else {
      AppLog.visits.error("update writeFailed: unknown visit")
      throw .writeFailed
    }
  }

  func latest(for place: PlaceSnapshot) throws(DataStoreError) -> PlaceVisit? {
    try visits().first { visit in
      if let id = place.restaurantId { return visit.restaurantId == id }
      let visited = PlaceSnapshot(
        restaurantId: visit.restaurantId, name: visit.restaurantName, latitude: visit.latitude,
        longitude: visit.longitude, address: nil, cuisine: visit.cuisine)
      return PlaceMatching.isSamePlace(visited, place)
    }
  }
}
