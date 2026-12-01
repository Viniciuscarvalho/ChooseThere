//
//  Models.swift
//  ChooseThere V2
//
//  Value types exchanged between layers (contracts C1 to C3). `SavedPlace` and
//  `PlaceVisit` are the contracts' `Restaurant` and `Visit`; the v1 types keep those names.
//

import Foundation

// MARK: - Place

nonisolated enum PlaceOrigin: String, Sendable {
  case catalog, manual, nearby
}

/// A place in the person's list. In u1 every place comes from the catalog.
nonisolated struct SavedPlace: Equatable, Identifiable, Sendable {
  var id: String
  var name: String
  var cuisine: Cuisine
  var category: String?
  var tags: [String] = []
  var address: String?
  var neighborhood: String?
  var city: String = "São Paulo"
  /// Latitude and longitude are both present or both absent.
  var latitude: Double?
  var longitude: Double?
  var links: [String] = []
  var phone: String?
  var instagram: String?
  var wantToGo = false
  var origin: PlaceOrigin = .catalog
  var archived = false
}

// MARK: - Visit

nonisolated enum WouldReturn: String, CaseIterable, Sendable {
  case yes, maybe, no
}

nonisolated enum VisitTag: String, CaseIterable, Sendable {
  case bomCustoBeneficio, ambienteAgradavel, atendimentoExcelente, comidaIncrivel, demorou, decepcionante
}

/// One recorded outing. Carries a snapshot of the place so it outlives it.
nonisolated struct PlaceVisit: Equatable, Identifiable, Sendable {
  var id: String
  var restaurantId: String
  var restaurantName: String
  var latitude: Double?
  var longitude: Double?
  var cuisine: Cuisine
  var tagsOfPlace: [String] = []
  /// The day of the outing, chosen by the person. Never in the future.
  var date: Date
  /// When the record was saved; breaks ties between visits of the same day (BR3.5).
  var recordedAt: Date
  var rating: Int
  var wouldReturn: WouldReturn?
  var matched: Bool?
  var tags: Set<VisitTag> = []
  var comment: String?
  var photo: Data?
}

// MARK: - Pending "Bora"

/// The "Bora" still without a record. There is at most one.
nonisolated struct PendingBora: Equatable, Identifiable, Sendable {
  var id: String
  var restaurantId: String?
  var restaurantName: String
  var latitude: Double?
  var longitude: Double?
  var address: String?
  var cuisine: Cuisine
  var createdAt: Date
}

// MARK: - Errors

nonisolated enum DataStoreError: Error, Equatable, Sendable {
  case openFailed, readFailed, writeFailed
}
