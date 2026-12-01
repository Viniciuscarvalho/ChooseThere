//
//  DrawRules.swift
//  ChooseThere V2
//
//  Pure rules of choosing and drawing (BR2.2, BR2.3, BR3.1, BR3.3, BR3.4).
//

import Foundation

// MARK: - Filters and round (contract C2)

nonisolated enum CravingState: Sendable {
  case neutral, included, excluded

  /// Each tap advances one state.
  var next: CravingState {
    switch self {
    case .neutral: .included
    case .included: .excluded
    case .excluded: .neutral
    }
  }
}

nonisolated struct DrawFilters: Equatable, Sendable {
  var source = PlaceSource.myList
  var distance = DistanceLimit.km3
  /// `nil` means everything; an empty set means nothing.
  var includedCuisines: Set<Cuisine>?
  var excludedCuisines: Set<Cuisine> = []
  var onlyWantToGo = false
}

extension DrawFilters {
  /// No craving marked as included becomes `nil` (everything), never an empty set.
  nonisolated init(marks: [Cuisine: CravingState], distance: DistanceLimit) {
    let included = Set(marks.filter { $0.value == .included }.keys)
    self.init(
      distance: distance,
      includedCuisines: included.isEmpty ? nil : included,
      excludedCuisines: Set(marks.filter { $0.value == .excluded }.keys))
  }
}

nonisolated struct DrawCount: Equatable, Sendable {
  var value: Int
  var includesRecents: Bool
}

nonisolated struct DrawRound: Equatable, Identifiable, Sendable {
  var id: String = UUID().uuidString
  var filters: DrawFilters
  var candidates: [SavedPlace]
  var current: SavedPlace
  var reason: String
  var redrawsLeft = 0
  var shownIds: [String]
  var skippedIds: [String] = []
  var recentsReleased = false
  var usedOwnListBecauseOffline = false
}

nonisolated enum DrawError: Error, Equatable, Sendable {
  case emptyList, noMatch, onlyWouldNotReturn, searchFailed, offline
  case data(DataStoreError)
}

// MARK: - Travel

nonisolated enum TravelMode: Equatable, Sendable {
  case walking, driving

  /// On foot up to 2 km, by car above (BR3.4).
  init(forMeters meters: Double) {
    self = meters <= 2_000 ? .walking : .driving
  }
}

nonisolated struct TravelTime: Equatable, Sendable {
  var minutes: Int
  var mode: TravelMode
}

// MARK: - Rules

nonisolated enum DrawRules {
  /// Distance applies only when both the person and the place have a position (BR2.2).
  static func candidates(
    from places: [SavedPlace], filters: DrawFilters, position: Coordinate?
  ) -> [SavedPlace] {
    places.filter { place in
      guard !place.archived, !filters.excludedCuisines.contains(place.cuisine) else { return false }
      if let included = filters.includedCuisines, !included.contains(place.cuisine) { return false }
      if filters.onlyWantToGo, !place.wantToGo { return false }
      if let limit = filters.distance.meters, let position, let coordinate = place.coordinate {
        return position.distance(to: coordinate) <= limit
      }
      return true
    }
  }

  /// Why there is no candidate: the distance, when removing it would leave some.
  static func emptyReason(places: [SavedPlace], filters: DrawFilters, position: Coordinate?) -> String {
    if let limit = filters.distance.meters,
      !candidates(from: places, filters: filters, position: nil).isEmpty
    {
      return "Nenhum lugar a até \(Int(limit / 1_000)) km daqui"
    }
    return "Nenhum lugar bate. Tire uma vontade evitada ou inclua outra"
  }

  /// One candidate with equal chance, decided before any animation (BR3.1).
  static func pick(
    from candidates: [SavedPlace], using generator: inout some RandomNumberGenerator
  ) -> SavedPlace? {
    candidates.randomElement(using: &generator)
  }

  /// The first sentence that applies (BR3.3).
  static func reason(latest: PlaceVisit?, travel: TravelTime?) -> String {
    if let latest, latest.rating >= 4 { return "Você deu nota alta da última vez" }
    if latest == nil { return "Você ainda não foi" }
    if let travel { return "Fica a \(travel.minutes) minutos" }
    return "Bate com o que você pediu"
  }
}

/// What the result screen shows; a missing datum disappears (BR3.4).
nonisolated struct ResultDetails: Equatable, Sendable {
  var name: String
  var sourceLine: String
  var distanceLine: String?

  init(place: SavedPlace, position: Coordinate?, travel: TravelTime?) {
    name = place.name
    sourceLine = ["Sua lista", place.cuisine.displayName, place.neighborhood]
      .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    guard let position, let coordinate = place.coordinate else { return }
    let kilometers = (position.distance(to: coordinate) / 1_000)
      .formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "pt_BR")))
    let time = travel.map { "\($0.minutes) min \($0.mode == .walking ? "a pé" : "de carro")" }
    distanceLine = ["\(kilometers) km", time].compactMap(\.self).joined(separator: " · ")
  }
}
