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

  init(
    store: any DataStoring,
    now: @escaping () -> Date = { Date() },
    calendar: Calendar = .current
  ) {
    self.store = store
    self.now = now
    self.calendar = calendar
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
    try store.transaction { context in
      if let saved = try context.places().first(where: { $0.id == restaurantId }) {
        visit.tagsOfPlace = saved.tags
        visit.latitude = saved.latitude
        visit.longitude = saved.longitude
      }
      try context.insert(visit)
      if let pending = try context.pendingBora(), VisitRules.isSame(pending, as: draft.place) {
        try context.replacePendingBora(with: nil)
      }
    }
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
  }

  func discardPendingBora() throws(DataStoreError) {
    try store.transaction { try $0.replacePendingBora(with: nil) }
  }

  func visits() throws(DataStoreError) -> [PlaceVisit] {
    let all = try store.read { try $0.visits(includingPhotos: false) }
    return VisitRules.latestFirst(all, calendar: calendar)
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
