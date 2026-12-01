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
}
