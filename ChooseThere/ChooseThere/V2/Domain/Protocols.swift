//
//  Protocols.swift
//  ChooseThere V2
//
//  Service boundaries of contracts C2 and C3.
//

import Foundation

// MARK: - Location (C2)

nonisolated enum LocationAuthorization: Sendable {
  case notDetermined, denied, authorized
}

@MainActor
protocol LocationProviding: AnyObject {
  var authorization: LocationAuthorization { get }
  /// The position already obtained, if any. Reading it never waits.
  var lastKnownPosition: Coordinate? { get }
  func requestPermission()
  /// `nil` without permission or when the system gives no position.
  func position() async -> Coordinate?
  /// `nil` when there is no position or no route.
  func travelTime(to destination: Coordinate) async -> TravelTime?
}

// MARK: - Position of a typed place (C6)

/// Finds where a typed place is, from its address or its name and city. `nil` for
/// anything that did not work: the place is saved anyway (BR17.2).
nonisolated protocol PlaceResolving: Sendable {
  func position(address: String?, name: String, city: String) async -> Coordinate?
}

// MARK: - Place images (C6)

/// The picture of a place, if there is one. Never needed: without it the screen shows
/// only the name (BR21.1).
nonisolated protocol ImageProviding: Sendable {
  /// The picture already on the device.
  func image(for restaurantId: String) async -> Data?
  /// One attempt to make it from Look Around; `nil` when there is none to be had.
  func generate(for place: PlaceSnapshot) async -> Data?
}

// MARK: - Editing places (C6)

@MainActor
protocol PlacesEditing {
  /// Deletes the place for good. Its visits stay with the name and position they kept
  /// (BR18.1). A place that is already gone is not an error.
  func remove(id: String) throws(DataStoreError)
  /// Sets or clears "Quero ir" on a saved place (BR19.1).
  func setWantToGo(id: String, _ value: Bool) throws(DataStoreError)
  /// "Quero ir" on a place that may still be only a result of Apple Maps: saves it with
  /// the mark in one write, or only marks the one already on the list (BR19.2).
  func markWantToGo(_ place: PlaceSnapshot) throws(DataStoreError) -> SavedPlace
}

// MARK: - Visits (C3)

nonisolated struct VisitDraft: Equatable, Sendable {
  var place: PlaceSnapshot
  var date: Date
  var rating: Int
  var wouldReturn: WouldReturn?
  var matched: Bool?
  var tags: Set<VisitTag> = []
  var comment: String?
  var photo: Data?
}

@MainActor
protocol VisitRecording {
  /// Saves the visit and ends the pending "Bora" of the same place, in one write.
  func register(_ draft: VisitDraft) throws(DataStoreError) -> PlaceVisit
  /// The pending "Bora", unless it expired.
  func pendingBora() throws(DataStoreError) -> PendingBora?
  /// Called only by Draw, after Maps opened.
  func setPendingBora(_ place: PlaceSnapshot) throws(DataStoreError)
  func discardPendingBora() throws(DataStoreError)
  /// Latest first (BR3.5). Photos are not loaded: the list does not read them (NFR5.2).
  func visits() throws(DataStoreError) -> [PlaceVisit]
  func latest(for place: PlaceSnapshot) throws(DataStoreError) -> PlaceVisit?
  /// The visits of one place, latest first, filtered by its id inside the store and
  /// without photos (BR20.2, NFR2.15, NFR5.9). Visits outlive the place they were made at.
  func visits(forRestaurant id: String) throws(DataStoreError) -> [PlaceVisit]
  /// One visit with its photo, to edit it.
  func visit(id: String) throws(DataStoreError) -> PlaceVisit?
  /// Changes what the person typed. The identity, the place and its snapshot, and
  /// `recordedAt` stay as saved (BR7.1).
  func update(_ visit: PlaceVisit) throws(DataStoreError)
  /// How many visits have this rating or more, imported and "Lugar removido" ones
  /// included. For the review request (BR25.2).
  func ratedHighCount(atLeast rating: Int) throws(DataStoreError) -> Int
}

extension VisitRecording {
  /// The slow way, over the list; `VisitService` counts in the store.
  func ratedHighCount(atLeast rating: Int) throws(DataStoreError) -> Int {
    try visits().filter { $0.rating >= rating }.count
  }
}

// MARK: - Review request (US6.4)

@MainActor
protocol ReviewPromptStoring {
  func load() -> ReviewPromptState
  /// Writes version and date together, only after the system was asked.
  func markPrompted(version: String, at date: Date)
}

@MainActor
protocol ReviewRequesting {
  /// Asks the system for its review request. `false` when there was no scene to show it
  /// in: nothing was asked.
  func request() async -> Bool
}
